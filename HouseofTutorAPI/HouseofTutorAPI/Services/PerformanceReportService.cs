using HouseofTutorAPI.Models;
using Microsoft.EntityFrameworkCore;
using System.Globalization;
using System.Text.RegularExpressions;
using static HouseofTutorAPI.Controllers.PerformanceController;

namespace HouseofTutorAPI.Services;

/// <summary>
/// Builds performance reports without adding a performance table. Grades come
/// from Student_Course, booked class progress from Request, attendance from the
/// group/make-up attendance tables, and tutor notes from Feedback.
/// </summary>
public sealed class PerformanceReportService
{
    private readonly HouseofTutorContext db;

    public PerformanceReportService(HouseofTutorContext db) => this.db = db;

    /// <summary>Students who have a direct or group relationship with this tutor.</summary>
    public async Task<List<PerformanceStudentDto>> GetStudents(
        int tutorId,
        CancellationToken cancellationToken = default)
    {
        var ids = await GetStudentIds(tutorId, cancellationToken);
        if (ids.Count == 0) return new List<PerformanceStudentDto>();

        var idList = ids.ToList();
        var names = await (
            from s in db.Students.AsNoTracking()
            join u in db.Users.AsNoTracking() on s.UserId equals u.UserId
            where idList.Contains(s.StudentId)
            select new { s.StudentId, Name = u.FullName ?? "Student" }
        ).ToListAsync(cancellationToken);
        var nameLookup = names.ToDictionary(x => x.StudentId, x => x.Name);

        return ids.Select(id => new PerformanceStudentDto
        {
            StudentId = id,
            Name = nameLookup.GetValueOrDefault(id, "Student")
        }).OrderBy(x => x.Name).ToList();
    }

    /// <summary>Prevents a tutor from requesting another tutor's student report.</summary>
    public async Task<bool> CanAccessStudent(
        int tutorId,
        int studentId,
        CancellationToken cancellationToken = default) =>
        (await GetStudentIds(tutorId, cancellationToken)).Contains(studentId);

    /// <summary>
    /// Builds a report for a student. When tutorId is supplied, only courses and
    /// records belonging to that tutor are returned.
    /// </summary>
    public async Task<PerformanceReportDto?> BuildReport(
        int studentId,
        int? tutorId = null,
        CancellationToken cancellationToken = default)
    {
        var student = await (
            from s in db.Students.AsNoTracking()
            join u in db.Users.AsNoTracking() on s.UserId equals u.UserId
            where s.StudentId == studentId
            select new { s.StudentId, Name = u.FullName ?? "Student" }
        ).FirstOrDefaultAsync(cancellationToken);
        if (student == null) return null;

        var allowedCourseIds = tutorId.HasValue
            ? await GetAllowedCourseIds(tutorId.Value, studentId, cancellationToken)
            : null;
        var allowedCourseIdList = allowedCourseIds?.ToList();

        // Booked classes use the same Accepted/Complete rule as the existing
        // student progress endpoint. Cancelled/replaced requests are excluded.
        IQueryable<Request> requestQuery = db.Requests.AsNoTracking()
            .Where(r => r.StudentId == studentId && r.CourseId.HasValue &&
                        (r.Status == "Accepted" || r.Status == "Complete"));
        if (tutorId.HasValue)
            requestQuery = requestQuery.Where(r => r.TutorId == tutorId.Value);

        var requestRows = await requestQuery
            .Select(r => new { r.CourseId, r.Status })
            .ToListAsync(cancellationToken);

        IQueryable<StudentCourse> studentCourseQuery = db.StudentCourses.AsNoTracking()
            .Where(sc => sc.StudentId == studentId);
        if (allowedCourseIdList != null)
            studentCourseQuery = studentCourseQuery.Where(sc => allowedCourseIdList.Contains(sc.CourseId));

        var courseRows = await studentCourseQuery
            .Select(sc => new { sc.CourseId, sc.Grade })
            .ToListAsync(cancellationToken);

        // Group attendance is included only for completed classes. A tutor can
        // see records they marked or classes they conducted.
        IQueryable<GroupClassAttendance> groupAttendanceQuery = db.GroupClassAttendances.AsNoTracking()
            .Where(a => a.StudentId == studentId);
        if (tutorId.HasValue)
        {
            var currentTutorId = tutorId.Value;
            groupAttendanceQuery = groupAttendanceQuery.Where(a =>
                a.MarkedByTutorId == currentTutorId || a.GroupClass.TutorId == currentTutorId);
        }

        var groupAttendanceRows = await (
            from a in groupAttendanceQuery
            join c in db.GroupClasses.AsNoTracking() on a.GroupClassId equals c.GroupClassId
            where c.Status == "Completed"
            select new
            {
                c.CourseId,
                c.ClassDate,
                c.StartTime,
                a.AttendanceStatus,
                a.MarkedDate,
                a.Remarks
            }
        ).ToListAsync(cancellationToken);

        IQueryable<MakeupClassStudent> makeupQuery = db.MakeupClassStudents.AsNoTracking()
            .Where(s => s.StudentId == studentId && s.InvitationStatus != "Rejected");
        if (tutorId.HasValue)
            makeupQuery = makeupQuery.Where(s => s.MakeupClass.TutorId == tutorId.Value);

        var makeupRows = await (
            from s in makeupQuery
            join m in db.MakeupClasses.AsNoTracking() on s.MakeupClassId equals m.MakeupClassId
            where m.Status == "Completed" && s.AttendanceStatus != null
            select new
            {
                m.CourseId,
                m.ClassDate,
                m.StartTime,
                s.AttendanceStatus,
                s.Remarks
            }
        ).ToListAsync(cancellationToken);

        var individualRows = await (
            from a in db.IndividualClassAttendances.AsNoTracking()
            join r in db.Requests.AsNoTracking() on a.RequestId equals r.RequestId
            where a.StudentId == studentId && (tutorId == null || a.TutorId == tutorId)
            select new { a.CourseId, a.ClassDate, a.StartTime, a.AttendanceStatus, a.Remarks, r.LeaveStatus }
        ).ToListAsync(cancellationToken);

        IQueryable<Feedback> feedbackQuery = db.Feedbacks.AsNoTracking()
            .Where(f => f.StudentId == studentId && f.CourseId.HasValue && f.FeedbackBy == "Tutor");
        if (tutorId.HasValue)
            feedbackQuery = feedbackQuery.Where(f => f.TutorId == tutorId.Value);

        var feedbackRows = await feedbackQuery
            .Select(f => new
            {
                f.CourseId,
                f.TutorId,
                f.Rating,
                f.Comment,
                f.FeedbackDate
            })
            .ToListAsync(cancellationToken);

        var tutorIds = feedbackRows
            .Where(f => f.TutorId.HasValue)
            .Select(f => f.TutorId!.Value)
            .Distinct()
            .ToList();
        var tutorNames = new Dictionary<int, string>();
        if (tutorIds.Count > 0)
        {
            tutorNames = await (
                from t in db.Tutors.AsNoTracking()
                join u in db.Users.AsNoTracking() on t.UserId equals u.UserId
                where tutorIds.Contains(t.TutorId)
                select new { t.TutorId, Name = u.FullName ?? "Tutor" }
            ).ToDictionaryAsync(x => x.TutorId, x => x.Name, cancellationToken);
        }

        var attendanceItems = new List<AttendanceItem>();
        foreach (var row in groupAttendanceRows)
        {
            var classDateTime = row.ClassDate.ToDateTime(row.StartTime);
            attendanceItems.Add(new AttendanceItem
            {
                CourseId = row.CourseId,
                Status = AttendanceRules.NormalizeStatus(row.AttendanceStatus) ?? row.AttendanceStatus ?? "Unknown",
                MarkedAt = row.MarkedDate ?? classDateTime,
                ClassDate = row.ClassDate.ToDateTime(TimeOnly.MinValue),
                ClassType = "Group class",
                Remarks = row.Remarks
            });
        }
        foreach (var row in makeupRows)
        {
            var classDateTime = row.ClassDate.ToDateTime(row.StartTime);
            attendanceItems.Add(new AttendanceItem
            {
                CourseId = row.CourseId,
                Status = AttendanceRules.NormalizeStatus(row.AttendanceStatus) ?? row.AttendanceStatus ?? "Unknown",
                MarkedAt = classDateTime,
                ClassDate = row.ClassDate.ToDateTime(TimeOnly.MinValue),
                ClassType = "Make-up class",
                Remarks = row.Remarks
            });
        }

        foreach (var row in individualRows)
        {
            attendanceItems.Add(new AttendanceItem
            {
                CourseId = row.CourseId,
                Status = AttendanceRules.NormalizeStatus(row.AttendanceStatus) ?? row.AttendanceStatus,
                LeaveStatus = row.LeaveStatus,
                MarkedAt = row.ClassDate.ToDateTime(row.StartTime),
                ClassDate = row.ClassDate.ToDateTime(TimeOnly.MinValue),
                ClassType = "One-to-one class",
                Remarks = row.Remarks
            });
        }
        // Excused classes and approved leave are listed but do not affect the percentage.
        var countedItems = attendanceItems.Where(a => AttendanceRules.Counted(a.Status, a.LeaveStatus)).ToList();

        var courseIds = new HashSet<int>();
        void AddCourse(int? courseId)
        {
            if (courseId.HasValue) courseIds.Add(courseId.Value);
        }
        foreach (var row in courseRows) AddCourse(row.CourseId);
        foreach (var row in requestRows) AddCourse(row.CourseId);
        foreach (var row in groupAttendanceRows) AddCourse(row.CourseId);
        foreach (var row in makeupRows) AddCourse(row.CourseId);
        foreach (var row in individualRows) AddCourse(row.CourseId);
        foreach (var row in feedbackRows) AddCourse(row.CourseId);

        var courseIdList = courseIds.ToList();
        var courseTitles = courseIdList.Count == 0
            ? new Dictionary<int, string>()
            : await db.Courses.AsNoTracking()
                .Where(c => courseIdList.Contains(c.CourseId))
                .ToDictionaryAsync(c => c.CourseId, c => c.CourseTitle ?? "Untitled course", cancellationToken);

        string CourseTitle(int courseId) =>
            courseTitles.GetValueOrDefault(courseId, "Untitled course");
        string? TutorName(int? tutorId)
        {
            if (!tutorId.HasValue) return null;
            return tutorNames.TryGetValue(tutorId.Value, out var name) ? name : null;
        }

        var courses = courseIds.Select(courseId =>
        {
            var courseRequests = requestRows.Where(r => r.CourseId == courseId).ToList();
            var courseAttendance = countedItems.Where(a => a.CourseId == courseId).ToList();
            var grade = courseRows.FirstOrDefault(r => r.CourseId == courseId)?.Grade;
            var total = courseRequests.Count;
            var completed = courseRequests.Count(r =>
                string.Equals(r.Status, "Complete", StringComparison.OrdinalIgnoreCase));
            var attended = courseAttendance.Count(a => AttendanceRules.Attended(a.Status));

            return new PerformanceCourseDto
            {
                CourseId = courseId,
                CourseTitle = CourseTitle(courseId),
                Grade = string.IsNullOrWhiteSpace(grade) ? null : grade.Trim(),
                GradePercentage = GradePercentage(grade),
                TotalClasses = total,
                CompletedClasses = completed,
                RemainingClasses = Math.Max(0, total - completed),
                CompletionPercentage = AttendanceReports.Percent(completed, total),
                AttendanceRecords = courseAttendance.Count,
                AttendancePercentage = AttendanceReports.Percent(attended, courseAttendance.Count)
            };
        }).OrderBy(c => c.CourseTitle).ToList();

        var attendance = attendanceItems
            .OrderByDescending(a => a.ClassDate ?? a.MarkedAt ?? DateTime.MinValue)
            .Select(a => new PerformanceAttendanceDto
            {
                CourseId = a.CourseId,
                CourseTitle = CourseTitle(a.CourseId),
                AttendanceStatus = a.Status,
                MarkedAt = a.MarkedAt,
                ClassDate = a.ClassDate,
                ClassType = a.ClassType,
                Remarks = a.Remarks
            })
            .ToList();

        var marks = courseRows
            .Where(r => !string.IsNullOrWhiteSpace(r.Grade))
            .Select(r => new PerformanceMarkDto
            {
                CourseId = r.CourseId,
                Title = CourseTitle(r.CourseId),
                AssessmentType = "Course grade",
                MarksObtained = GradePercentage(r.Grade),
                TotalMarks = 100,
                AssessmentDate = null,
                Grade = r.Grade!.Trim()
            })
            .OrderBy(m => m.Title)
            .ToList();

        var notes = feedbackRows
            .Where(f => !string.IsNullOrWhiteSpace(f.Comment) || f.Rating.HasValue)
            .OrderByDescending(f => f.FeedbackDate)
            .Select(f => new PerformanceNoteDto
            {
                CourseId = f.CourseId!.Value,
                CourseTitle = CourseTitle(f.CourseId.Value),
                Note = string.IsNullOrWhiteSpace(f.Comment)
                    ? $"Tutor rating: {f.Rating}/5"
                    : f.Comment.Trim(),
                CreatedAt = f.FeedbackDate,
                TutorName = TutorName(f.TutorId),
                Rating = f.Rating
            })
            .ToList();

        var numericGrades = courseRows
            .Select(r => GradePercentage(r.Grade))
            .Where(value => value.HasValue)
            .Select(value => value!.Value)
            .ToList();

        return new PerformanceReportDto
        {
            StudentId = student.StudentId,
            StudentName = student.Name,
            AttendanceRecords = countedItems.Count,
            AttendancePercentage = AttendanceReports.Percent(
                countedItems.Count(a => AttendanceRules.Attended(a.Status)),
                countedItems.Count),
            AverageMarks = numericGrades.Count == 0 ? null : Math.Round(numericGrades.Average(), 1),
            GradedCourses = courseRows.Count(r => !string.IsNullOrWhiteSpace(r.Grade)),
            TotalClasses = courses.Sum(c => c.TotalClasses),
            CompletedClasses = courses.Sum(c => c.CompletedClasses),
            Courses = courses,
            Marks = marks,
            Attendance = attendance,
            Notes = notes
        };
    }

    private async Task<HashSet<int>> GetStudentIds(int tutorId, CancellationToken cancellationToken)
    {
        var ids = new HashSet<int>();

        ids.UnionWith(await db.Requests.AsNoTracking()
            .Where(r => r.TutorId == tutorId && r.StudentId.HasValue &&
                        (r.Status == "Accepted" || r.Status == "Complete" || r.Status == "Cancelled"))
            .Select(r => r.StudentId!.Value)
            .ToListAsync(cancellationToken));

        var groupIds = await db.StudyGroups.AsNoTracking()
            .Where(g => g.TutorId == tutorId)
            .Select(g => g.StudyGroupId)
            .ToListAsync(cancellationToken);
        if (groupIds.Count > 0)
        {
            ids.UnionWith(await db.StudyGroupMembers.AsNoTracking()
                .Where(m => m.Status == "Active" && groupIds.Contains(m.StudyGroupId))
                .Select(m => m.StudentId)
                .ToListAsync(cancellationToken));
        }

        ids.UnionWith(await (
            from a in db.GroupClassAttendances.AsNoTracking()
            join c in db.GroupClasses.AsNoTracking() on a.GroupClassId equals c.GroupClassId
            where a.MarkedByTutorId == tutorId || c.TutorId == tutorId
            select a.StudentId
        ).ToListAsync(cancellationToken));

        ids.UnionWith(await (
            from s in db.MakeupClassStudents.AsNoTracking()
            join m in db.MakeupClasses.AsNoTracking() on s.MakeupClassId equals m.MakeupClassId
            where m.TutorId == tutorId && s.InvitationStatus != "Rejected"
            select s.StudentId
        ).ToListAsync(cancellationToken));

        return ids;
    }

    private async Task<HashSet<int>> GetAllowedCourseIds(
        int tutorId,
        int studentId,
        CancellationToken cancellationToken)
    {
        var ids = new HashSet<int>();

        ids.UnionWith(await db.Requests.AsNoTracking()
            .Where(r => r.TutorId == tutorId && r.StudentId == studentId && r.CourseId.HasValue &&
                        (r.Status == "Accepted" || r.Status == "Complete" || r.Status == "Cancelled"))
            .Select(r => r.CourseId!.Value)
            .ToListAsync(cancellationToken));

        var groupIds = await db.StudyGroups.AsNoTracking()
            .Where(g => g.TutorId == tutorId)
            .Select(g => g.StudyGroupId)
            .ToListAsync(cancellationToken);
        if (groupIds.Count > 0)
        {
            ids.UnionWith(await (
                from m in db.StudyGroupMembers.AsNoTracking()
                join g in db.StudyGroups.AsNoTracking() on m.StudyGroupId equals g.StudyGroupId
                where m.StudentId == studentId && m.Status == "Active" && groupIds.Contains(g.StudyGroupId)
                select g.CourseId
            ).ToListAsync(cancellationToken));
        }

        ids.UnionWith(await (
            from a in db.GroupClassAttendances.AsNoTracking()
            join c in db.GroupClasses.AsNoTracking() on a.GroupClassId equals c.GroupClassId
            where a.StudentId == studentId && (a.MarkedByTutorId == tutorId || c.TutorId == tutorId)
            select c.CourseId
        ).ToListAsync(cancellationToken));

        ids.UnionWith(await (
            from s in db.MakeupClassStudents.AsNoTracking()
            join m in db.MakeupClasses.AsNoTracking() on s.MakeupClassId equals m.MakeupClassId
            where s.StudentId == studentId && m.TutorId == tutorId && s.InvitationStatus != "Rejected"
            select m.CourseId
        ).ToListAsync(cancellationToken));

        ids.UnionWith(await db.Feedbacks.AsNoTracking()
            .Where(f => f.StudentId == studentId && f.TutorId == tutorId && f.CourseId.HasValue)
            .Select(f => f.CourseId!.Value)
            .ToListAsync(cancellationToken));

        return ids;
    }

    /// <summary>
    /// Numeric grades (85, 85%, or 85/100) can be averaged. Letter grades are
    /// still returned verbatim and are not converted into invented marks.
    /// </summary>
    private static double? GradePercentage(string? grade)
    {
        if (string.IsNullOrWhiteSpace(grade)) return null;
        var match = Regex.Match(
            grade.Trim(),
            @"^(\d+(?:\.\d+)?)\s*(?:%\s*|/\s*100)?$",
            RegexOptions.IgnoreCase | RegexOptions.CultureInvariant);
        if (!match.Success ||
            !double.TryParse(match.Groups[1].Value, NumberStyles.Number,
                CultureInfo.InvariantCulture, out var value) ||
            value < 0 || value > 100)
            return null;
        return Math.Round(value, 1);
    }

    private sealed class AttendanceItem
    {
        public int CourseId { get; set; }
        public string Status { get; set; } = string.Empty;
        public string? LeaveStatus { get; set; }
        public DateTime? MarkedAt { get; set; }
        public DateTime? ClassDate { get; set; }
        public string ClassType { get; set; } = string.Empty;
        public string? Remarks { get; set; }
    }
}