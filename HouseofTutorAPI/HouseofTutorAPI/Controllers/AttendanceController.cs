using System.Security.Claims;
using HouseofTutorAPI.Models;
using HouseofTutorAPI.Services;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;

namespace HouseofTutorAPI.Controllers
{
    // Attendance for LT group study sessions of Non-Visiting tutors.
    [Route("api/[controller]")]
    [ApiController]
    public class AttendanceController : ControllerBase
    {
        private readonly HouseofTutorContext db;
        public AttendanceController(HouseofTutorContext _db) => db = _db;

        private ObjectResult NotNonVisiting() => StatusCode(403,
            new { message = "Group attendance is only available to approved Non-Visiting tutors." });

        private Task<StudyGroup?> OwnGroup(int groupId, int tutorId) =>
            db.StudyGroups.FirstOrDefaultAsync(g => g.StudyGroupId == groupId && g.TutorId == tutorId);

        /// <summary>Every current member of the group.</summary>
        private Task<List<int>> ActiveMembers(int groupId) =>
            db.StudyGroupMembers
                .Where(m => m.StudyGroupId == groupId && m.Status == "Active")
                .Select(m => m.StudentId).ToListAsync();

        // ---------------------------------------------------------------- Group members

        /// <summary>The group's class list, for every member.</summary>
        [Authorize(Roles = "Student")]
        [HttpGet("student/groups/{groupId}/classes")]
        public async Task<IActionResult> MemberClasses(int groupId)
        {
            var userId = int.Parse(User.FindFirstValue(ClaimTypes.NameIdentifier)!);
            var studentId = await db.Students.Where(s => s.UserId == userId)
                .Select(s => (int?)s.StudentId).FirstOrDefaultAsync();
            var group = await db.StudyGroups.FirstOrDefaultAsync(g => g.StudyGroupId == groupId
                && db.StudyGroupMembers.Any(m => m.StudyGroupId == g.StudyGroupId
                    && m.StudentId == studentId && m.Status == "Active"));
            if (group == null) return NotFound(new { message = "Study group not found." });

            var mine = await db.GroupClassAttendances
                .Where(a => a.StudentId == studentId && a.GroupClass.StudyGroupId == groupId
                            && a.GroupClass.Status == "Completed")
                .Select(a => new { a.GroupClass.ClassDate, a.GroupClass.StartTime, a.AttendanceStatus })
                .ToListAsync();

            return Ok((await db.ScheduledClasses(group)).Select(s => new
            {
                s.RequestId,
                s.ClassDate,
                s.StartTime,
                s.EndTime,
                attendanceStatus = mine
                    .FirstOrDefault(a => a.ClassDate == s.ClassDate && a.StartTime == s.StartTime)?.AttendanceStatus
            }));
        }

        // ---------------------------------------------------------------- Tutor

        [Authorize(Roles = "Tutor")]
        [HttpGet("tutor/eligibility")]
        public async Task<IActionResult> Eligibility() =>
            Ok(new { eligible = await db.NonVisitingTutor(User) != null });

        [Authorize(Roles = "Tutor")]
        [HttpGet("tutor/groups")]
        public async Task<IActionResult> Groups()
        {
            var tutor = await db.NonVisitingTutor(User);
            if (tutor == null) return NotNonVisiting();

            var groups = await (
                from g in db.StudyGroups
                join c in db.Courses on g.CourseId equals c.CourseId
                where g.TutorId == tutor.TutorId && g.Status != "Cancelled"
                orderby c.CourseTitle, g.GroupName
                select new
                {
                    g.StudyGroupId,
                    g.GroupName,
                    g.CourseId,
                    c.CourseTitle,
                    g.Status,
                    MemberCount = db.StudyGroupMembers.Count(m =>
                        m.StudyGroupId == g.StudyGroupId && m.Status == "Active"),
                    ClassCount = db.GroupClasses.Count(x =>
                        x.StudyGroupId == g.StudyGroupId && x.Status == "Completed")
                }).ToListAsync();

            return Ok(groups);
        }

        /// <summary>Everything the "take attendance" screen needs for a given date.</summary>
        [Authorize(Roles = "Tutor")]
        [HttpGet("tutor/groups/{groupId}/class-form")]
        public async Task<IActionResult> ClassForm(int groupId)
        {
            var tutor = await db.NonVisitingTutor(User);
            if (tutor == null) return NotNonVisiting();
            var group = await OwnGroup(groupId, tutor.TutorId);
            if (group == null) return NotFound(new { message = "Study group not found." });

            var memberIds = await ActiveMembers(groupId);
            var names = await db.StudentNames(memberIds);

            var covered = await db.GroupClassTopics
                .Where(x => x.GroupClass.StudyGroupId == groupId && x.GroupClass.Status == "Completed")
                .Select(x => x.TopicId).Distinct().ToListAsync();
            var topics = await db.CourseTopics
                .Where(t => t.CourseId == group.CourseId && t.Status == "Active")
                .OrderBy(t => t.TopicOrder).ThenBy(t => t.TopicId)
                .Select(t => new { t.TopicId, t.TopicName })
                .ToListAsync();

            // Classes the tutor can pick from: scheduled up to today, with the ones already marked flagged.
            var today = DateOnly.FromDateTime(DateTime.Now);
            var schedule = await db.ScheduledClasses(group);
            var taken = await db.GroupClasses
                .Where(c => c.StudyGroupId == groupId && c.Status == "Completed")
                .Select(c => new { c.ClassDate, c.StartTime }).ToListAsync();

            return Ok(new
            {
                group.StudyGroupId,
                group.GroupName,
                group.CourseId,
                scheduledClasses = schedule.Where(s => s.ClassDate <= today).Reverse().Select(s => new
                {
                    s.RequestId,
                    s.ClassDate,
                    s.StartTime,
                    s.EndTime,
                    marked = taken.Any(t => t.ClassDate == s.ClassDate && t.StartTime == s.StartTime)
                }),
                nextClassDate = schedule.FirstOrDefault(s => s.ClassDate > today)?.ClassDate,
                students = memberIds
                    .Select(id => new { studentId = id, studentName = names.GetValueOrDefault(id, "Student") })
                    .OrderBy(s => s.studentName),
                topics = topics.Select(t => new
                {
                    t.TopicId,
                    t.TopicName,
                    alreadyCovered = covered.Contains(t.TopicId)
                })
            });
        }

        [Authorize(Roles = "Tutor")]
        [HttpPost("tutor/groups/{groupId}/classes")]
        public Task<IActionResult> CreateClass(int groupId, [FromBody] SaveGroupClassDto dto) =>
            TrySaveClass(groupId, null, dto);

        [Authorize(Roles = "Tutor")]
        [HttpPut("tutor/classes/{classId}")]
        public async Task<IActionResult> UpdateClass(int classId, [FromBody] SaveGroupClassDto dto)
        {
            var groupId = await db.GroupClasses.Where(c => c.GroupClassId == classId)
                .Select(c => (int?)c.StudyGroupId).FirstOrDefaultAsync();
            if (groupId == null) return NotFound(new { message = "Class not found." });
            return await TrySaveClass(groupId.Value, classId, dto);
        }

        private async Task<IActionResult> TrySaveClass(int groupId, int? classId, SaveGroupClassDto dto)
        {
            try
            {
                return await SaveClass(groupId, classId, dto);
            }
            catch (Exception ex) when (ex is DbUpdateException || ex.InnerException is DbUpdateException
                                       || (ex.InnerException?.Message ?? ex.Message)
                                           .Contains("deadlock", StringComparison.OrdinalIgnoreCase))
            {
                return Conflict(new { message = "Another change happened at the same time. Please try again." });
            }
        }

        private async Task<IActionResult> SaveClass(int groupId, int? classId, SaveGroupClassDto dto)
        {
            var tutor = await db.NonVisitingTutor(User);
            if (tutor == null) return NotNonVisiting();
            var group = await OwnGroup(groupId, tutor.TutorId);
            if (group == null) return NotFound(new { message = "Study group not found." });
            if (classId == null && (group.Status == "Cancelled" || group.Status == "Completed"))
                return BadRequest(new { message = $"This group is {group.Status.ToLower()}." });

            if (dto.ClassDate == default) return BadRequest(new { message = "Class date is required." });
            if (dto.ClassDate > DateOnly.FromDateTime(DateTime.Now))
                return BadRequest(new { message = "Attendance cannot be marked for a future date." });
            if (dto.StartTime >= dto.EndTime)
                return BadRequest(new { message = "End time must be after start time." });
            if ((dto.Remarks?.Length ?? 0) > 500)
                return BadRequest(new { message = "Remarks can be at most 500 characters." });

            GroupClass? existing = null;
            if (classId != null)
            {
                existing = await db.GroupClasses.Include(c => c.Topics).Include(c => c.Attendance)
                    .FirstAsync(c => c.GroupClassId == classId);
                if (existing.TutorId != tutor.TutorId) return NotFound(new { message = "Class not found." });
            }

            var topicIds = dto.TopicIds?.Distinct().ToList() ?? new();
            if (topicIds.Count == 0)
                return BadRequest(new { message = "Select at least one topic covered in this class." });

            // Topics already saved on this class may since have been deactivated.
            var alreadyOnClass = existing?.Topics.Select(t => t.TopicId).ToList() ?? new();
            int validTopics = await db.CourseTopics.CountAsync(t =>
                topicIds.Contains(t.TopicId) && t.CourseId == group.CourseId &&
                (t.Status == "Active" || alreadyOnClass.Contains(t.TopicId)));
            if (validTopics != topicIds.Count)
                return BadRequest(new { message = "One or more topics do not belong to this group's subject." });

            // Editing keeps the original class list; a new class covers everyone in the group.
            var expected = existing != null
                ? existing.Attendance.Select(a => a.StudentId).ToList()
                : await ActiveMembers(groupId);
            if (expected.Count == 0)
                return BadRequest(new { message = "This group has no students." });

            var entries = dto.Attendance ?? new();
            if (entries.Count != expected.Count ||
                !entries.Select(e => e.StudentId).ToHashSet().SetEquals(expected))
                return BadRequest(new { message = "Mark attendance exactly once for every enrolled student." });
            if (entries.Any(e => AttendanceRules.NormalizeStatus(e.Status) == null))
                return BadRequest(new { message = "Attendance must be Present, Absent, Late or Excused." });
            if (entries.Any(e => (e.Remarks?.Length ?? 0) > 300))
                return BadRequest(new { message = "Student remarks can be at most 300 characters." });

            if (existing == null && !(await db.ScheduledClasses(group)).Any(s =>
                    s.ClassDate == dto.ClassDate && s.StartTime == dto.StartTime && s.EndTime == dto.EndTime))
                return BadRequest(new { message = "Select one of this group's scheduled classes." });

            // Serializable: a double-submitted form cannot create the same class twice.
            await using var transaction =
                await db.Database.BeginTransactionAsync(System.Data.IsolationLevel.Serializable);

            var clash = await db.ClassClash(tutor.TutorId, dto.ClassDate, dto.StartTime, dto.EndTime,
                ignoreGroupClassId: classId);
            if (clash != null) return Conflict(new { message = clash });

            var groupClass = existing ?? new GroupClass
            {
                StudyGroupId = groupId,
                TutorId = tutor.TutorId,
                CourseId = group.CourseId,
                Status = "Completed",
                CreatedDate = DateTime.Now
            };
            groupClass.ClassDate = dto.ClassDate;
            groupClass.StartTime = dto.StartTime;
            groupClass.EndTime = dto.EndTime;
            groupClass.Remarks = dto.Remarks?.Trim();
            if (existing == null) db.GroupClasses.Add(groupClass);

            foreach (var removed in groupClass.Topics.Where(t => !topicIds.Contains(t.TopicId)).ToList())
                db.GroupClassTopics.Remove(removed);
            foreach (var id in topicIds.Where(id => !alreadyOnClass.Contains(id)))
                groupClass.Topics.Add(new GroupClassTopic { TopicId = id, CreatedDate = DateTime.Now });

            foreach (var entry in entries)
            {
                var record = groupClass.Attendance.FirstOrDefault(a => a.StudentId == entry.StudentId);
                if (record == null)
                {
                    record = new GroupClassAttendance { StudentId = entry.StudentId };
                    groupClass.Attendance.Add(record);
                }
                record.AttendanceStatus = AttendanceRules.NormalizeStatus(entry.Status)!;
                record.Remarks = entry.Remarks?.Trim();
                record.MarkedByTutorId = tutor.TutorId;
                record.MarkedDate = DateTime.Now;
            }

            await db.SaveChangesAsync();
            await db.ReleaseUnneededMakeups(group.CourseId, expected);
            await transaction.CommitAsync();

            return Ok(new
            {
                message = existing == null ? "Attendance saved." : "Attendance updated.",
                groupClass.GroupClassId
            });
        }

        [Authorize(Roles = "Tutor")]
        [HttpGet("tutor/groups/{groupId}/classes")]
        public async Task<IActionResult> ClassHistory(int groupId)
        {
            var tutor = await db.NonVisitingTutor(User);
            if (tutor == null) return NotNonVisiting();
            if (await OwnGroup(groupId, tutor.TutorId) == null)
                return NotFound(new { message = "Study group not found." });

            var classes = await db.GroupClasses
                .Include(c => c.Topics).Include(c => c.Attendance)
                .Where(c => c.StudyGroupId == groupId && c.TutorId == tutor.TutorId && c.Status == "Completed")
                .OrderByDescending(c => c.ClassDate).ThenByDescending(c => c.StartTime)
                .AsNoTracking().ToListAsync();

            var topics = await db.TopicNames(classes.SelectMany(c => c.Topics).Select(t => t.TopicId));
            var names = await db.StudentNames(classes.SelectMany(c => c.Attendance).Select(a => a.StudentId));

            return Ok(classes.Select(c => new
            {
                c.GroupClassId,
                c.ClassDate,
                c.StartTime,
                c.EndTime,
                c.Remarks,
                Topics = c.Topics.Select(t => new { t.TopicId, TopicName = topics[t.TopicId] }),
                Attendance = c.Attendance.Select(a => new
                {
                    a.StudentId,
                    StudentName = names.GetValueOrDefault(a.StudentId, "Student"),
                    a.AttendanceStatus,
                    a.Remarks
                }).OrderBy(a => a.StudentName)
            }));
        }

        /// <summary>Every student of a group with their attendance figures.</summary>
        [Authorize(Roles = "Tutor")]
        [HttpGet("tutor/groups/{groupId}/students")]
        public async Task<IActionResult> GroupStudents(int groupId)
        {
            var tutor = await db.NonVisitingTutor(User);
            if (tutor == null) return NotNonVisiting();
            var group = await OwnGroup(groupId, tutor.TutorId);
            if (group == null) return NotFound(new { message = "Study group not found." });

            var records = await db.GroupClassAttendances
                .Where(a => a.GroupClass.StudyGroupId == groupId && a.GroupClass.Status == "Completed")
                .Select(a => new { a.StudentId, a.AttendanceStatus }).ToListAsync();
            var ids = await db.StudyGroupMembers
                .Where(m => m.StudyGroupId == groupId && m.Status == "Active")
                .Select(m => m.StudentId).ToListAsync();
            ids = ids.Union(records.Select(r => r.StudentId)).ToList();

            var names = await db.StudentNames(ids);
            var missed = await db.MissedTopics(group.CourseId, ids);

            return Ok(ids.Select(id =>
            {
                var mine = records.Where(r => r.StudentId == id).ToList();
                int attended = mine.Count(r => AttendanceRules.Attended(r.AttendanceStatus));
                return new
                {
                    studentId = id,
                    studentName = names.GetValueOrDefault(id, "Student"),
                    totalClasses = mine.Count,
                    attendedClasses = attended,
                    missedClasses = mine.Count - attended,
                    attendancePercentage = AttendanceReports.Percent(attended, mine.Count),
                    outstandingTopics = missed.Count(m =>
                        m.StudentId == id && m.StudyGroupId == groupId && m.IsOutstanding)
                };
            }).OrderBy(s => s.studentName));
        }

        [Authorize(Roles = "Tutor")]
        [HttpGet("tutor/groups/{groupId}/students/{studentId}")]
        public async Task<IActionResult> TutorStudentReport(int groupId, int studentId)
        {
            var tutor = await db.NonVisitingTutor(User);
            if (tutor == null) return NotNonVisiting();
            if (await OwnGroup(groupId, tutor.TutorId) == null)
                return NotFound(new { message = "Study group not found." });
            var report = await db.Report(groupId, studentId);
            return report == null ? NotFound(new { message = "No records for this student." }) : Ok(report);
        }

        // ---------------------------------------------------------------- Student

        private async Task<int?> OwnStudentId()
        {
            var userId = User.UserId();
            return await db.Students.Where(s => s.UserId == userId)
                .Select(s => (int?)s.StudentId).FirstOrDefaultAsync();
        }

        [Authorize(Roles = "Student")]
        [HttpGet("student/summary")]
        public async Task<IActionResult> StudentSummary()
        {
            var id = await OwnStudentId();
            return id == null ? NotFound(new { message = "Student not found." }) : Ok(await db.Summary(id.Value));
        }

        [Authorize(Roles = "Student")]
        [HttpGet("student/groups/{groupId}")]
        public async Task<IActionResult> StudentReport(int groupId)
        {
            var id = await OwnStudentId();
            var report = id == null ? null : await db.Report(groupId, id.Value);
            return report == null ? NotFound(new { message = "No records for this group." }) : Ok(report);
        }

        // ---------------------------------------------------------------- Parent

        private async Task<bool> IsMyChild(int studentId) =>
            (await db.ChildIds(User.UserId() ?? 0)).Contains(studentId);

        [Authorize(Roles = "Parent")]
        [HttpGet("parent/children/{studentId}/summary")]
        public async Task<IActionResult> ChildSummary(int studentId)
        {
            if (!await IsMyChild(studentId))
                return StatusCode(403, new { message = "This student does not belong to you." });
            return Ok(await db.Summary(studentId));
        }

        [Authorize(Roles = "Parent")]
        [HttpGet("parent/children/{studentId}/groups/{groupId}")]
        public async Task<IActionResult> ChildReport(int studentId, int groupId)
        {
            if (!await IsMyChild(studentId))
                return StatusCode(403, new { message = "This student does not belong to you." });
            var report = await db.Report(groupId, studentId);
            return report == null ? NotFound(new { message = "No records for this group." }) : Ok(report);
        }
    }
    public class TopicInputDto
    {
        public string? TopicName { get; set; }
        public string? Description { get; set; }
    }

    public class AddTopicsDto
    {
        public List<TopicInputDto>? Topics { get; set; }
    }

    public class UpdateTopicDto
    {
        public string? TopicName { get; set; }
        public string? Description { get; set; }
        public int? TopicOrder { get; set; }
        public string? Status { get; set; }
    }

    public class StudentAttendanceInputDto
    {
        public int StudentId { get; set; }
        public string? Status { get; set; }
        public string? Remarks { get; set; }
    }

    public class SaveGroupClassDto
    {
        public DateOnly ClassDate { get; set; }
        public TimeOnly StartTime { get; set; }
        public TimeOnly EndTime { get; set; }
        public string? Remarks { get; set; }
        public List<int>? TopicIds { get; set; }
        public List<StudentAttendanceInputDto>? Attendance { get; set; }
    }

    public class CreateMakeupClassDto
    {
        public int StudyGroupId { get; set; }
        public DateOnly ClassDate { get; set; }
        public TimeOnly StartTime { get; set; }
        public TimeOnly EndTime { get; set; }
        public int? LtRoomId { get; set; }
        public string? Remarks { get; set; }
        public List<int>? TopicIds { get; set; }
        public List<int>? StudentIds { get; set; }
    }

    public class MarkMakeupAttendanceDto
    {
        public List<StudentAttendanceInputDto>? Attendance { get; set; }
    }
}