using System.Data;
using HouseofTutorAPI.Models;
using HouseofTutorAPI.Services;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;

namespace HouseofTutorAPI.Controllers;

public sealed record AssessmentInput(
    int CourseId, int? StudyGroupId, string? AssessmentType, string? Title, string? Description,
    string? Instructions, decimal TotalMarks, decimal PassingMarks, DateOnly? AssessmentDate,
    DateTime? SubmissionDeadline, List<int>? TopicIds);

public sealed record RetakeInput(DateOnly? AssessmentDate, DateTime? SubmissionDeadline, List<int>? StudentIds);
public sealed record MarkEntry(int StudentId, decimal? Marks, bool IsAbsent, string? Feedback);
public sealed record MarksInput(List<MarkEntry>? Entries);
public sealed record PublishResultsInput(List<int>? StudentIds);
public sealed record CorrectionInput(decimal? Marks, bool IsAbsent, string? Feedback, string? Reason);
public sealed record ReviewInput(decimal? Marks, string? Feedback);
public sealed record ResubmissionInput(DateTime? Until);

/// <summary>Tutor's assessment management. Every record is limited to the logged-in tutor.</summary>
[ApiController]
[Route("api/assessments")]
[Authorize(Roles = "Tutor")]
public sealed class AssessmentController : ControllerBase
{
    private static readonly string[] Types = { "Quiz", "Assignment", "MonthlyTest", "MidTerm", "Final" };

    private readonly HouseofTutorContext db;
    private readonly AcademicNotifications notify;
    public AssessmentController(HouseofTutorContext db, AcademicNotifications notify)
    {
        this.db = db;
        this.notify = notify;
    }

    private Task<Tutor?> Me() => db.ActiveTutor(User.UserId());
    private ObjectResult NotTutor() => StatusCode(403, new { message = "Only an approved tutor can manage assessments." });
    private NotFoundObjectResult NoAssessment() => NotFound(new { message = "Assessment not found." });
    private BadRequestObjectResult Bad(string message) => BadRequest(new { message });

    private Task<Assessment?> Own(int id, int tutorId) =>
        db.Assessments.Include(a => a.Topics).FirstOrDefaultAsync(a => a.AssessmentId == id && a.TutorId == tutorId);

    /// <summary>Courses, topics and study groups the tutor can use in the create form.</summary>
    [HttpGet("options")]
    public async Task<IActionResult> Options()
    {
        var tutor = await Me();
        if (tutor == null) return NotTutor();
        var teaching = await db.Teaching(tutor.TutorId);
        var courseIds = teaching.Select(x => x.CourseId).Distinct().ToList();
        var titles = await db.CourseTitles(courseIds);
        var topics = await db.CourseTopics.AsNoTracking()
            .Where(t => courseIds.Contains(t.CourseId) && t.Status == "Active")
            .OrderBy(t => t.TopicOrder).ThenBy(t => t.TopicId).ToListAsync();
        var groups = await db.StudyGroups.AsNoTracking()
            .Where(g => g.TutorId == tutor.TutorId && g.Status != "Cancelled").ToListAsync();
        return Ok(courseIds.OrderBy(id => titles.GetValueOrDefault(id)).Select(id => new
        {
            courseId = id,
            courseTitle = titles.GetValueOrDefault(id, "Untitled course"),
            studentCount = teaching.Count(x => x.CourseId == id),
            topics = topics.Where(t => t.CourseId == id).Select(t => new { t.TopicId, t.TopicName }),
            groups = groups.Where(g => g.CourseId == id).Select(g => new { g.StudyGroupId, g.GroupName })
        }));
    }

    [HttpGet]
    public async Task<IActionResult> List(string? type = null, int? courseId = null, string? status = null)
    {
        var tutor = await Me();
        if (tutor == null) return NotTutor();
        var query = db.Assessments.AsNoTracking().Where(a => a.TutorId == tutor.TutorId);
        if (!string.IsNullOrWhiteSpace(type))
        {
            var types = type.Split(',');
            query = query.Where(a => types.Contains(a.AssessmentType));
        }
        if (courseId != null) query = query.Where(a => a.CourseId == courseId);
        if (!string.IsNullOrWhiteSpace(status)) query = query.Where(a => a.Status == status);
        var rows = await query.OrderByDescending(a => a.AssessmentDate).ThenByDescending(a => a.AssessmentId)
            .Select(a => new
            {
                a.AssessmentId,
                a.CourseId,
                a.AssessmentType,
                a.Title,
                a.AssessmentDate,
                a.SubmissionDeadline,
                a.TotalMarks,
                a.PassingMarks,
                a.Status,
                a.RetakeOfAssessmentId,
                studentCount = a.Students.Count,
                publishedCount = a.Students.Count(s => s.ResultPublishedAt != null)
            }).ToListAsync();
        var titles = await db.CourseTitles(rows.Select(r => r.CourseId));
        return Ok(rows.Select(r => new
        {
            r.AssessmentId,
            r.CourseId,
            courseTitle = titles.GetValueOrDefault(r.CourseId, "Untitled course"),
            r.AssessmentType,
            r.Title,
            r.AssessmentDate,
            r.SubmissionDeadline,
            r.TotalMarks,
            r.PassingMarks,
            r.Status,
            r.RetakeOfAssessmentId,
            r.studentCount,
            r.publishedCount
        }));
    }

    private async Task<string?> Validate(AssessmentInput input, int tutorId)
    {
        if (!Types.Contains(input.AssessmentType)) return "Choose a valid assessment type.";
        if (string.IsNullOrWhiteSpace(input.Title)) return "Enter a title.";
        if (input.Title.Trim().Length > 150) return "The title can be at most 150 characters.";
        if ((input.Description?.Length ?? 0) > 1000) return "The description can be at most 1000 characters.";
        if ((input.Instructions?.Length ?? 0) > 2000) return "Instructions can be at most 2000 characters.";
        if (input.TotalMarks <= 0 || input.TotalMarks > 99999) return "Total marks must be between 0 and 99999.";
        if (input.PassingMarks < 0) return "Passing marks cannot be negative.";
        if (input.PassingMarks > input.TotalMarks) return "Passing marks cannot be more than total marks.";
        if (decimal.Round(input.TotalMarks, 2) != input.TotalMarks
            || decimal.Round(input.PassingMarks, 2) != input.PassingMarks)
            return "Use at most two decimal places.";
        if (input.AssessmentDate == null) return "Choose the assessment date.";
        if (input.AssessmentType == "Assignment" && input.SubmissionDeadline == null)
            return "An assignment needs a submission deadline.";
        if (!(await db.Teaching(tutorId)).Any(x => x.CourseId == input.CourseId))
            return "You have no enrolled students for this subject.";
        if (input.StudyGroupId != null && !await db.StudyGroups.AnyAsync(g => g.StudyGroupId == input.StudyGroupId
                && g.TutorId == tutorId && g.CourseId == input.CourseId))
            return "That study group is not yours for this subject.";
        var topics = input.TopicIds?.Distinct().ToList() ?? new();
        if (topics.Count > 0 && await db.CourseTopics.CountAsync(t =>
                topics.Contains(t.TopicId) && t.CourseId == input.CourseId && t.Status == "Active") != topics.Count)
            return "One or more topics do not belong to this subject.";
        return null;
    }

    private static void Apply(Assessment a, AssessmentInput input)
    {
        a.CourseId = input.CourseId;
        a.StudyGroupId = input.StudyGroupId;
        a.AssessmentType = input.AssessmentType!;
        a.Title = input.Title!.Trim();
        a.Description = input.Description?.Trim();
        a.Instructions = input.Instructions?.Trim();
        a.TotalMarks = input.TotalMarks;
        a.PassingMarks = input.PassingMarks;
        a.AssessmentDate = input.AssessmentDate!.Value;
        a.SubmissionDeadline = input.AssessmentType == "Assignment" ? input.SubmissionDeadline : null;
    }

    [HttpPost]
    public async Task<IActionResult> Create(AssessmentInput input)
    {
        var tutor = await Me();
        if (tutor == null) return NotTutor();
        var error = await Validate(input, tutor.TutorId);
        if (error != null) return Bad(error);
        var a = new Assessment { TutorId = tutor.TutorId, Status = "Draft", CreatedAt = DateTime.UtcNow };
        Apply(a, input);
        a.Topics = (input.TopicIds ?? new()).Distinct().Select(t => new AssessmentTopic { TopicId = t }).ToList();
        db.Assessments.Add(a);
        await db.SaveChangesAsync();
        return Ok(new { message = "Draft saved.", a.AssessmentId });
    }

    /// <summary>Details can only change before publication.</summary>
    [HttpPut("{id:int}")]
    public async Task<IActionResult> Update(int id, AssessmentInput input)
    {
        var tutor = await Me();
        if (tutor == null) return NotTutor();
        var a = await Own(id, tutor.TutorId);
        if (a == null) return NoAssessment();
        if (a.Status != "Draft") return Conflict(new { message = "A published assessment cannot be edited." });
        var error = await Validate(input, tutor.TutorId);
        if (error != null) return Bad(error);
        if (a.RetakeOfAssessmentId != null && (input.CourseId != a.CourseId || input.AssessmentType != a.AssessmentType))
            return Bad("A retake keeps the subject and type of the original.");
        Apply(a, input);
        a.UpdatedAt = DateTime.UtcNow;
        var wanted = (input.TopicIds ?? new()).Distinct().ToList();
        db.AssessmentTopics.RemoveRange(a.Topics.Where(t => !wanted.Contains(t.TopicId)));
        foreach (var topic in wanted.Where(t => a.Topics.All(x => x.TopicId != t)))
            a.Topics.Add(new AssessmentTopic { TopicId = topic });
        await db.SaveChangesAsync();
        return Ok(new { message = "Draft updated.", a.AssessmentId });
    }

    /// <summary>Assessment with its student list: enrolled students plus anyone already on record.</summary>
    [HttpGet("{id:int}")]
    public async Task<IActionResult> Detail(int id)
    {
        var tutor = await Me();
        if (tutor == null) return NotTutor();
        var a = await Own(id, tutor.TutorId);
        if (a == null) return NoAssessment();

        var eligible = await db.EligibleStudents(tutor.TutorId, a.CourseId, a.StudyGroupId);
        if (a.Status == "Published" && a.RetakeOfAssessmentId == null) await AddToRoster(a, eligible);

        var rows = await db.AssessmentStudents.AsNoTracking().Include(s => s.Files)
            .Where(s => s.AssessmentId == id).ToListAsync();
        var shown = rows.Select(r => r.StudentId)
            .Union(a.Status == "Draft" && a.RetakeOfAssessmentId == null ? eligible : new List<int>()).ToList();
        var names = await db.StudentNames(shown);
        var rowIds = rows.Select(r => r.AssessmentStudentId).ToList();
        var corrected = await db.AssessmentMarkCorrections.AsNoTracking()
            .Where(c => rowIds.Contains(c.AssessmentStudentId))
            .GroupBy(c => c.AssessmentStudentId).Select(g => new { g.Key, Count = g.Count() })
            .ToDictionaryAsync(x => x.Key, x => x.Count);

        // For a retake, show what each student got in the original.
        var originals = a.RetakeOfAssessmentId == null
            ? new Dictionary<int, decimal?>()
            : await db.AssessmentStudents.AsNoTracking()
                .Where(s => s.AssessmentId == a.RetakeOfAssessmentId)
                .ToDictionaryAsync(s => s.StudentId, s => s.ObtainedMarks);

        var topicIds = a.Topics.Select(t => t.TopicId).ToList();
        var topicNames = await db.TopicNames(topicIds);
        var title = (await db.CourseTitles(new[] { a.CourseId })).GetValueOrDefault(a.CourseId, "Untitled course");

        return Ok(new
        {
            a.AssessmentId,
            a.CourseId,
            courseTitle = title,
            a.StudyGroupId,
            a.AssessmentType,
            a.Title,
            a.Description,
            a.Instructions,
            a.QuestionFileName,
            a.TotalMarks,
            a.PassingMarks,
            a.AssessmentDate,
            a.SubmissionDeadline,
            a.Status,
            a.RetakeOfAssessmentId,
            topicIds,
            topicNames = topicIds.Select(t => topicNames.GetValueOrDefault(t, "Topic")),
            students = shown.Select(studentId =>
            {
                var r = rows.FirstOrDefault(x => x.StudentId == studentId);
                decimal? percentage = r?.ObtainedMarks == null
                    ? null : AcademicCalculator.Percentage(r.ObtainedMarks.Value, a.TotalMarks);
                return new
                {
                    studentId,
                    name = names.GetValueOrDefault(studentId, "Student"),
                    enrolled = eligible.Contains(studentId),
                    marks = r?.ObtainedMarks,
                    isAbsent = r?.IsAbsent ?? false,
                    percentage,
                    result = r == null || (r.ObtainedMarks == null && !r.IsAbsent) ? null
                        : r.IsAbsent ? "Absent" : r.ObtainedMarks >= a.PassingMarks ? "Passed" : "Failed",
                    feedback = r?.Feedback,
                    published = r?.ResultPublishedAt != null,
                    corrections = r == null ? 0 : corrected.GetValueOrDefault(r.AssessmentStudentId),
                    originalMarks = originals.GetValueOrDefault(studentId),
                    submissionStatus = a.AssessmentType == "Assignment"
                        ? AcademicCalculator.AssignmentStatus(r?.SubmittedAt, r?.IsLate ?? false, r?.ReviewedAt,
                            r?.ResultPublishedAt)
                        : null,
                    submittedAt = r?.SubmittedAt,
                    resubmissionUntil = r?.ResubmissionUntil,
                    files = (r?.Files ?? new()).OrderByDescending(f => f.UploadedAt).Select(f => new
                    {
                        f.FileId,
                        f.OriginalName,
                        f.SizeBytes,
                        f.UploadedAt,
                        f.IsCurrent
                    })
                };
            }).OrderBy(s => s.name)
        });
    }

    private async Task<List<int>> AddToRoster(Assessment a, List<int> studentIds)
    {
        var existing = await db.AssessmentStudents.Where(s => s.AssessmentId == a.AssessmentId)
            .Select(s => s.StudentId).ToListAsync();
        var added = studentIds.Except(existing).ToList();
        if (added.Count == 0) return existing;
        db.AssessmentStudents.AddRange(added.Select(id => new AssessmentStudent
        {
            AssessmentId = a.AssessmentId,
            StudentId = id
        }));
        try
        {
            await db.SaveChangesAsync();
            await notify.Published(a, added);
        }
        catch (DbUpdateException)
        {
            // Another request added the same rows first; the unique key kept them single.
            foreach (var entry in db.ChangeTracker.Entries<AssessmentStudent>().ToList())
                entry.State = EntityState.Detached;
        }
        return existing.Concat(added).ToList();
    }

    [HttpPost("{id:int}/publish")]
    public async Task<IActionResult> Publish(int id)
    {
        var tutor = await Me();
        if (tutor == null) return NotTutor();
        var a = await Own(id, tutor.TutorId);
        if (a == null) return NoAssessment();
        if (a.Status != "Draft") return Conflict(new { message = "This assessment is already published." });
        if (a.AssessmentType == "Assignment" && a.SubmissionDeadline <= PakistanTime.Now())
            return Bad("The submission deadline must be in the future.");

        var eligible = await db.EligibleStudents(tutor.TutorId, a.CourseId, a.StudyGroupId);
        var rows = await db.AssessmentStudents.Where(s => s.AssessmentId == id).ToListAsync();
        var students = a.RetakeOfAssessmentId == null ? eligible
            : rows.Select(r => r.StudentId).Intersect(eligible).ToList();
        if (students.Count == 0) return Bad("No enrolled students to publish to.");

        db.AssessmentStudents.AddRange(students.Except(rows.Select(r => r.StudentId))
            .Select(s => new AssessmentStudent { AssessmentId = id, StudentId = s }));
        a.Status = "Published";
        a.PublishedAt = DateTime.UtcNow;
        await db.SaveChangesAsync();
        await notify.Published(a, students);
        return Ok(new { message = $"Published to {students.Count} student(s)." });
    }

    [HttpPost("{id:int}/close")]
    public async Task<IActionResult> Close(int id)
    {
        var tutor = await Me();
        if (tutor == null) return NotTutor();
        var a = await Own(id, tutor.TutorId);
        if (a == null) return NoAssessment();
        if (a.Status != "Published") return Conflict(new { message = "Only a published assessment can be closed." });
        a.Status = "Closed";
        a.ClosedAt = DateTime.UtcNow;
        await db.SaveChangesAsync();
        return Ok(new { message = "Assessment closed." });
    }

    /// <summary>A retake is a new assessment linked to the original, which stays untouched.</summary>
    [HttpPost("{id:int}/retake")]
    public async Task<IActionResult> Retake(int id, RetakeInput input)
    {
        var tutor = await Me();
        if (tutor == null) return NotTutor();
        var source = await Own(id, tutor.TutorId);
        if (source == null) return NoAssessment();
        if (source.Status == "Draft") return Bad("Publish the original before creating a retake.");
        if (input.AssessmentDate == null) return Bad("Choose the retake date.");
        if (source.AssessmentType == "Assignment" && input.SubmissionDeadline == null)
            return Bad("An assignment needs a submission deadline.");

        var rootId = source.RetakeOfAssessmentId ?? source.AssessmentId;
        var rootStudents = await db.AssessmentStudents.Where(s => s.AssessmentId == rootId)
            .Select(s => s.StudentId).ToListAsync();
        var eligible = await db.EligibleStudents(tutor.TutorId, source.CourseId, source.StudyGroupId);
        var students = (input.StudentIds ?? new()).Distinct().ToList();
        if (students.Count == 0) return Bad("Select the students who will retake.");
        if (students.Any(s => !eligible.Contains(s) || !rootStudents.Contains(s)))
            return Bad("Every selected student must be enrolled and part of the original assessment.");

        var retake = new Assessment
        {
            TutorId = tutor.TutorId,
            CourseId = source.CourseId,
            StudyGroupId = source.StudyGroupId,
            AssessmentType = source.AssessmentType,
            Title = source.Title.Length > 141 ? source.Title[..141] : source.Title,
            Description = source.Description,
            Instructions = source.Instructions,
            TotalMarks = source.TotalMarks,
            PassingMarks = source.PassingMarks,
            AssessmentDate = input.AssessmentDate.Value,
            SubmissionDeadline = source.AssessmentType == "Assignment" ? input.SubmissionDeadline : null,
            Status = "Draft",
            RetakeOfAssessmentId = rootId,
            CreatedAt = DateTime.UtcNow,
            Topics = source.Topics.Select(t => new AssessmentTopic { TopicId = t.TopicId }).ToList(),
            Students = students.Select(s => new AssessmentStudent { StudentId = s }).ToList()
        };
        db.Assessments.Add(retake);
        await db.SaveChangesAsync();
        return Ok(new { message = "Retake draft created. Publish it when ready.", retake.AssessmentId });
    }

    /// <summary>Saves draft marks. Published marks can only change through a correction.</summary>
    [HttpPut("{id:int}/marks")]
    public async Task<IActionResult> SaveMarks(int id, MarksInput input)
    {
        var tutor = await Me();
        if (tutor == null) return NotTutor();
        var a = await Own(id, tutor.TutorId);
        if (a == null) return NoAssessment();
        if (a.Status == "Draft") return Bad("Publish the assessment before entering marks.");
        var entries = input.Entries ?? new();
        if (entries.Count == 0) return Bad("There are no marks to save.");
        if (entries.Select(e => e.StudentId).Distinct().Count() != entries.Count)
            return Bad("Each student can appear only once.");

        var eligible = await db.EligibleStudents(tutor.TutorId, a.CourseId, a.StudyGroupId);
        var rows = await db.AssessmentStudents.Where(s => s.AssessmentId == id).ToListAsync();
        var names = await db.StudentNames(entries.Select(e => e.StudentId));
        foreach (var e in entries)
        {
            var name = names.GetValueOrDefault(e.StudentId, "A student");
            var row = rows.FirstOrDefault(r => r.StudentId == e.StudentId);
            if (!eligible.Contains(e.StudentId) || (row == null && a.RetakeOfAssessmentId != null))
                return Bad($"{name} is not enrolled for this assessment.");
            if (row?.ResultPublishedAt != null)
                return Conflict(new { message = $"{name}'s result is published. Use Correct to change it." });
            var error = AcademicCalculator.ValidateMarks(e.Marks, e.IsAbsent, a.TotalMarks);
            if (error != null) return Bad($"{name}: {error}");
            if ((e.Feedback?.Length ?? 0) > 2000) return Bad($"{name}: feedback is too long.");

            if (row == null)
            {
                row = new AssessmentStudent { AssessmentId = id, StudentId = e.StudentId };
                db.AssessmentStudents.Add(row);
            }
            row.ObtainedMarks = e.Marks;
            row.IsAbsent = e.IsAbsent;
            row.Feedback = string.IsNullOrWhiteSpace(e.Feedback) ? null : e.Feedback.Trim();
            row.MarkedAt = DateTime.UtcNow;
        }
        try { await db.SaveChangesAsync(); }
        catch (DbUpdateException)
        {
            return Conflict(new { message = "These marks changed at the same time. Reload and try again." });
        }
        return Ok(new { message = "Marks saved as draft." });
    }

    /// <summary>Publishes every saved, unpublished result (or only the selected students').</summary>
    [HttpPost("{id:int}/publish-results")]
    public async Task<IActionResult> PublishResults(int id, PublishResultsInput input)
    {
        var tutor = await Me();
        if (tutor == null) return NotTutor();
        var a = await Own(id, tutor.TutorId);
        if (a == null) return NoAssessment();
        if (a.Status == "Draft") return Bad("Publish the assessment first.");
        var rows = await db.AssessmentStudents
            .Where(s => s.AssessmentId == id && s.ResultPublishedAt == null
                        && (s.ObtainedMarks != null || s.IsAbsent)).ToListAsync();
        if (input.StudentIds is { Count: > 0 })
            rows = rows.Where(r => input.StudentIds.Contains(r.StudentId)).ToList();
        if (rows.Count == 0) return Bad("There are no new saved marks to publish.");
        if (rows.Any(r => AcademicCalculator.ValidateMarks(r.ObtainedMarks, r.IsAbsent, a.TotalMarks) != null))
            return Bad("A saved mark is not valid. Correct it and save again.");
        var now = DateTime.UtcNow;
        foreach (var row in rows) row.ResultPublishedAt = now;
        try { await db.SaveChangesAsync(); }
        catch (DbUpdateConcurrencyException)
        {
            return Conflict(new { message = "These results changed at the same time. Reload and try again." });
        }
        foreach (var row in rows)
        {
            await notify.Result(a, row);
            await notify.CheckThreshold(row.StudentId, a.CourseId, a.AssessmentId);
        }
        return Ok(new { message = $"Published {rows.Count} result(s)." });
    }

    [HttpPost("{id:int}/students/{studentId:int}/correct")]
    public async Task<IActionResult> Correct(int id, int studentId, CorrectionInput input)
    {
        var tutor = await Me();
        if (tutor == null) return NotTutor();
        var a = await Own(id, tutor.TutorId);
        if (a == null) return NoAssessment();
        var row = await db.AssessmentStudents.FirstOrDefaultAsync(s => s.AssessmentId == id && s.StudentId == studentId);
        if (row == null) return NotFound(new { message = "No result for this student." });
        if (row.ResultPublishedAt == null) return Bad("This result is still a draft; edit and save it instead.");
        var reason = input.Reason?.Trim() ?? "";
        if (reason.Length == 0) return Bad("Enter the reason for the correction.");
        if (reason.Length > 500) return Bad("The reason can be at most 500 characters.");
        if (!input.IsAbsent && input.Marks == null) return Bad("Enter the corrected marks or mark as absent.");
        var error = AcademicCalculator.ValidateMarks(input.Marks, input.IsAbsent, a.TotalMarks);
        if (error != null) return Bad(error);
        if ((input.Feedback?.Length ?? 0) > 2000) return Bad("Feedback is too long.");
        if (row.ObtainedMarks == input.Marks && row.IsAbsent == input.IsAbsent)
            return Bad("The corrected value is the same as the current one.");

        var correction = new AssessmentMarkCorrection
        {
            AssessmentStudentId = row.AssessmentStudentId,
            OldMarks = row.ObtainedMarks,
            OldIsAbsent = row.IsAbsent,
            NewMarks = input.Marks,
            NewIsAbsent = input.IsAbsent,
            Reason = reason,
            CorrectedByTutorId = tutor.TutorId,
            CorrectedAt = DateTime.UtcNow
        };
        db.AssessmentMarkCorrections.Add(correction);
        row.ObtainedMarks = input.Marks;
        row.IsAbsent = input.IsAbsent;
        if (input.Feedback != null) row.Feedback = input.Feedback.Trim();
        row.MarkedAt = DateTime.UtcNow;
        try { await db.SaveChangesAsync(); }
        catch (DbUpdateConcurrencyException)
        {
            return Conflict(new { message = "This result changed at the same time. Reload and try again." });
        }
        await notify.Corrected(a, row, correction.CorrectionId);
        await notify.CheckThreshold(studentId, a.CourseId, id);
        return Ok(new { message = "Result corrected. The earlier value is kept in history." });
    }

    [HttpGet("{id:int}/students/{studentId:int}/history")]
    public async Task<IActionResult> History(int id, int studentId)
    {
        var tutor = await Me();
        if (tutor == null) return NotTutor();
        if (await Own(id, tutor.TutorId) == null) return NoAssessment();
        var rows = await (
            from c in db.AssessmentMarkCorrections.AsNoTracking()
            join s in db.AssessmentStudents.AsNoTracking() on c.AssessmentStudentId equals s.AssessmentStudentId
            where s.AssessmentId == id && s.StudentId == studentId
            orderby c.CorrectionId
            select new
            {
                c.OldMarks,
                c.OldIsAbsent,
                c.NewMarks,
                c.NewIsAbsent,
                c.Reason,
                c.CorrectedByTutorId,
                c.CorrectedAt
            }).ToListAsync();
        var names = await db.TutorNames(rows.Select(r => r.CorrectedByTutorId));
        return Ok(rows.Select(r => new
        {
            r.OldMarks,
            r.OldIsAbsent,
            r.NewMarks,
            r.NewIsAbsent,
            r.Reason,
            correctedBy = names.GetValueOrDefault(r.CorrectedByTutorId, "Tutor"),
            correctedAt = DateTime.SpecifyKind(r.CorrectedAt, DateTimeKind.Utc)
        }));
    }

    private async Task<(Assessment?, AssessmentStudent?)> Assignment(int id, int studentId, int tutorId)
    {
        var a = await Own(id, tutorId);
        if (a == null || a.AssessmentType != "Assignment") return (null, null);
        return (a, await db.AssessmentStudents.FirstOrDefaultAsync(s => s.AssessmentId == id && s.StudentId == studentId));
    }

    /// <summary>Marks a submission as reviewed. Marks stay a draft until results are published.</summary>
    [HttpPost("{id:int}/students/{studentId:int}/review")]
    public async Task<IActionResult> Review(int id, int studentId, ReviewInput input)
    {
        var tutor = await Me();
        if (tutor == null) return NotTutor();
        var (a, row) = await Assignment(id, studentId, tutor.TutorId);
        if (a == null || row == null) return NotFound(new { message = "Submission not found." });
        if (row.SubmittedAt == null) return Bad("This student has not submitted yet.");
        if (row.ResultPublishedAt != null) return Conflict(new { message = "The result is published. Use Correct to change it." });
        var error = AcademicCalculator.ValidateMarks(input.Marks, false, a.TotalMarks);
        if (error != null) return Bad(error);
        if ((input.Feedback?.Length ?? 0) > 2000) return Bad("Feedback is too long.");
        if (input.Marks != null)
        {
            row.ObtainedMarks = input.Marks;
            row.IsAbsent = false;
            row.MarkedAt = DateTime.UtcNow;
        }
        row.Feedback = string.IsNullOrWhiteSpace(input.Feedback) ? null : input.Feedback.Trim();
        row.ReviewedAt = DateTime.UtcNow;
        row.ResubmissionUntil = null;
        await db.SaveChangesAsync();
        await notify.Reviewed(a, row);
        return Ok(new { message = "Submission reviewed." });
    }

    [HttpPost("{id:int}/students/{studentId:int}/allow-resubmission")]
    public async Task<IActionResult> AllowResubmission(int id, int studentId, ResubmissionInput input)
    {
        var tutor = await Me();
        if (tutor == null) return NotTutor();
        var (a, row) = await Assignment(id, studentId, tutor.TutorId);
        if (a == null || row == null || a.Status == "Draft") return NotFound(new { message = "Submission not found." });
        if (row.ResultPublishedAt != null) return Conflict(new { message = "The result is already published." });
        if (input.Until == null || input.Until <= PakistanTime.Now())
            return Bad("Choose a future date and time for resubmission.");
        row.ResubmissionUntil = input.Until;
        row.ReviewedAt = null;
        await db.SaveChangesAsync();
        return Ok(new { message = "Resubmission allowed." });
    }
}
