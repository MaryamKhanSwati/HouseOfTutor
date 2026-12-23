using System.Data;
using HouseofTutorAPI.Models;
using HouseofTutorAPI.Services;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;

namespace HouseofTutorAPI.Controllers
{
    /// <summary>Make-up classes for topics missed by Non-Visiting (LT) study groups.</summary>
    [Route("api/[controller]")]
    [ApiController]
    public class MakeupClassController : ControllerBase
    {
        private readonly HouseofTutorContext db;
        public MakeupClassController(HouseofTutorContext _db) => db = _db;

        private ObjectResult NotNonVisiting() => StatusCode(403,
            new { message = "Make-up classes are only available to approved Non-Visiting tutors." });

        private Task<StudyGroup?> OwnGroup(int groupId, int tutorId) =>
            db.StudyGroups.FirstOrDefaultAsync(g =>
                g.StudyGroupId == groupId && g.TutorId == tutorId && g.Status != "Cancelled");

        /// <summary>Outstanding missed topics of the group's current members.</summary>
        private async Task<List<MissedTopic>> Outstanding(StudyGroup group)
        {
            var members = await db.StudyGroupMembers
                .Where(m => m.StudyGroupId == group.StudyGroupId && m.Status == "Active")
                .Select(m => m.StudentId).ToListAsync();
            return (await db.MissedTopics(group.CourseId, members))
                .Where(m => m.StudyGroupId == group.StudyGroupId && m.IsOutstanding).ToList();
        }

        // ------------------------------------------------ Creation wizard (tutor)

        /// <summary>Step 1: subjects the tutor runs groups for, with their groups.</summary>
        [Authorize(Roles = "Tutor")]
        [HttpGet("tutor/courses")]
        public async Task<IActionResult> Courses()
        {
            var tutor = await db.NonVisitingTutor(User);
            if (tutor == null) return NotNonVisiting();

            var groups = await (
                from g in db.StudyGroups
                join c in db.Courses on g.CourseId equals c.CourseId
                where g.TutorId == tutor.TutorId && g.Status != "Cancelled"
                select new { g.CourseId, c.CourseTitle, g.StudyGroupId, g.GroupName }).ToListAsync();

            return Ok(groups.GroupBy(g => new { g.CourseId, g.CourseTitle })
                .OrderBy(g => g.Key.CourseTitle)
                .Select(g => new
                {
                    g.Key.CourseId,
                    g.Key.CourseTitle,
                    groups = g.Select(x => new { x.StudyGroupId, x.GroupName }).OrderBy(x => x.GroupName)
                }));
        }

        /// <summary>Step 2: only topics somebody in the group missed and has no make-up booked for.</summary>
        [Authorize(Roles = "Tutor")]
        [HttpGet("tutor/groups/{groupId}/missed-topics")]
        public async Task<IActionResult> MissedTopics(int groupId)
        {
            var tutor = await db.NonVisitingTutor(User);
            if (tutor == null) return NotNonVisiting();
            var group = await OwnGroup(groupId, tutor.TutorId);
            if (group == null) return NotFound(new { message = "Study group not found." });

            var pending = (await Outstanding(group)).Where(m => m.State == "Pending").ToList();
            var names = await db.TopicNames(pending.Select(m => m.TopicId));

            return Ok(pending.GroupBy(m => m.TopicId)
                .Select(g => new { topicId = g.Key, topicName = names[g.Key], studentCount = g.Count() })
                .OrderBy(t => t.topicName));
        }

        /// <summary>Step 3: students who missed any of the selected topics.</summary>
        [Authorize(Roles = "Tutor")]
        [HttpGet("tutor/groups/{groupId}/missed-students")]
        public async Task<IActionResult> MissedStudents(int groupId, [FromQuery] List<int> topicIds)
        {
            var tutor = await db.NonVisitingTutor(User);
            if (tutor == null) return NotNonVisiting();
            var group = await OwnGroup(groupId, tutor.TutorId);
            if (group == null) return NotFound(new { message = "Study group not found." });

            var missed = (await Outstanding(group)).Where(m => topicIds.Contains(m.TopicId)).ToList();
            var names = await db.StudentNames(missed.Select(m => m.StudentId));
            var topics = await db.TopicNames(missed.Select(m => m.TopicId));

            return Ok(missed.GroupBy(m => m.StudentId)
                .Where(g => g.Any(m => m.State == "Pending"))
                .Select(g => new
                {
                    studentId = g.Key,
                    studentName = names.GetValueOrDefault(g.Key, "Student"),
                    missedTopics = g.Where(m => m.State == "Pending")
                        .Select(m => new { m.TopicId, topicName = topics[m.TopicId], m.MissedOn }),
                    // Selecting one of these again would duplicate a booked make-up.
                    alreadyScheduled = g.Where(m => m.State == "MakeupScheduled")
                        .Select(m => new { m.TopicId, topicName = topics[m.TopicId] })
                })
                .OrderBy(s => s.studentName));
        }

        [Authorize(Roles = "Tutor")]
        [HttpGet("tutor/rooms")]
        public async Task<IActionResult> Rooms()
        {
            if (await db.NonVisitingTutor(User) == null) return NotNonVisiting();
            return Ok(await db.LtRooms.Where(r => r.Status == "Active").OrderBy(r => r.RoomName)
                .Select(r => new { r.LtRoomId, r.RoomName }).ToListAsync());
        }

        /// <summary>Step 4: create and schedule, then notify students and parents.</summary>
        [Authorize(Roles = "Tutor")]
        [HttpPost("tutor")]
        public async Task<IActionResult> Create([FromBody] CreateMakeupClassDto dto)
        {
            var tutor = await db.NonVisitingTutor(User);
            if (tutor == null) return NotNonVisiting();

            var topicIds = dto.TopicIds?.Distinct().ToList() ?? new();
            var studentIds = dto.StudentIds?.Distinct().ToList() ?? new();
            if (topicIds.Count == 0) return BadRequest(new { message = "Select at least one missed topic." });
            if (studentIds.Count == 0) return BadRequest(new { message = "Select at least one student." });
            if (dto.StartTime >= dto.EndTime)
                return BadRequest(new { message = "End time must be after start time." });
            if (dto.ClassDate.ToDateTime(dto.StartTime) <= PakistanTime.Now())
                return BadRequest(new { message = "The make-up class must be scheduled in the future." });
            if ((dto.Remarks?.Length ?? 0) > 500)
                return BadRequest(new { message = "Remarks can be at most 500 characters." });

            try
            {
                // Serializable: two simultaneous requests cannot both pass the duplicate check.
                await using var transaction = await db.Database.BeginTransactionAsync(IsolationLevel.Serializable);

                var group = await OwnGroup(dto.StudyGroupId, tutor.TutorId);
                if (group == null) return NotFound(new { message = "Study group not found." });

                var missed = (await Outstanding(group))
                    .Where(m => topicIds.Contains(m.TopicId) && studentIds.Contains(m.StudentId)).ToList();
                var studentNames = await db.StudentNames(studentIds);
                var topicNames = await db.TopicNames(topicIds);

                var duplicate = missed.FirstOrDefault(m => m.State == "MakeupScheduled");
                if (duplicate != null)
                    return Conflict(new
                    {
                        message = $"{studentNames.GetValueOrDefault(duplicate.StudentId, "A student")} already has a make-up class for \"{topicNames[duplicate.TopicId]}\"."
                    });
                if (studentIds.Any(id => missed.All(m => m.StudentId != id)))
                    return BadRequest(new { message = "Every selected student must have missed at least one selected topic." });
                if (topicIds.Any(id => missed.All(m => m.TopicId != id)))
                    return BadRequest(new { message = "Every selected topic must have been missed by at least one selected student." });

                var clash = await db.ClassClash(tutor.TutorId, dto.ClassDate, dto.StartTime, dto.EndTime);
                if (clash != null) return Conflict(new { message = clash });

                bool studentBusy = await db.MakeupClassStudents.AnyAsync(s =>
                    studentIds.Contains(s.StudentId) && s.InvitationStatus != "Rejected"
                    && s.MakeupClass.Status == "Scheduled" && s.MakeupClass.ClassDate == dto.ClassDate
                    && s.MakeupClass.StartTime < dto.EndTime && dto.StartTime < s.MakeupClass.EndTime);
                if (studentBusy)
                    return Conflict(new { message = "A selected student already has a make-up class at this time." });

                LtRoom? room = null;
                if (dto.LtRoomId != null)
                {
                    room = await db.LtRooms.FirstOrDefaultAsync(r => r.LtRoomId == dto.LtRoomId);
                    if (room == null) return BadRequest(new { message = "LT room not found." });
                    var problem = await db.RoomProblem(room, dto.ClassDate, dto.StartTime, dto.EndTime);
                    if (problem != null) return Conflict(new { message = problem });
                }

                var makeup = new MakeupClass
                {
                    TutorId = tutor.TutorId,
                    CourseId = group.CourseId,
                    StudyGroupId = group.StudyGroupId,
                    ClassDate = dto.ClassDate,
                    StartTime = dto.StartTime,
                    EndTime = dto.EndTime,
                    Status = "Scheduled",
                    Remarks = dto.Remarks?.Trim(),
                    CreatedDate = PakistanTime.Now(),
                    Topics = topicIds.Select(id => new MakeupClassTopic { TopicId = id }).ToList(),
                    Students = studentIds.Select(id => new MakeupClassStudent
                    {
                        StudentId = id,
                        InvitationStatus = "Invited",
                        SelectedDate = PakistanTime.Now()
                    }).ToList()
                };
                db.MakeupClasses.Add(makeup);

                if (room != null)
                {
                    db.LtRoomBookings.Add(new LtRoomBooking
                    {
                        LtRoomId = room.LtRoomId,
                        TutorId = tutor.TutorId,
                        CourseId = group.CourseId,
                        StudyGroupId = group.StudyGroupId,
                        Day = dto.ClassDate.DayOfWeek.ToString(),
                        StartTime = dto.StartTime,
                        EndTime = dto.EndTime,
                        ClassDate = dto.ClassDate,
                        Status = "Booked",
                        CreatedDate = PakistanTime.Now()
                    });
                }
                await db.SaveChangesAsync();

                var courseTitle = await db.Courses.Where(c => c.CourseId == group.CourseId)
                    .Select(c => c.CourseTitle).FirstOrDefaultAsync();
                await db.NotifyStudentsAndParents(studentIds, "MakeupScheduled", $"Make-up class: {courseTitle}",
                    $"{courseTitle} make-up class on {dto.ClassDate:ddd, dd MMM yyyy}, {dto.StartTime:HH\\:mm}-{dto.EndTime:HH\\:mm}" +
                    (room != null ? $" in {room.RoomName}" : "") +
                    $". Topics: {string.Join(", ", topicIds.Select(id => topicNames[id]))}.",
                    makeup.MakeupClassId);
                await db.SaveChangesAsync();
                await transaction.CommitAsync();

                return Ok(new { message = "Make-up class scheduled and notifications sent.", makeup.MakeupClassId });
            }
            catch (Exception ex) when (ex is DbUpdateException || ex.InnerException is DbUpdateException
                                       || (ex.InnerException?.Message ?? ex.Message)
                                           .Contains("deadlock", StringComparison.OrdinalIgnoreCase))
            {
                return Conflict(new { message = "Another change happened at the same time. Please try again." });
            }
        }

        // ------------------------------------------------ Managing (tutor)

        [Authorize(Roles = "Tutor")]
        [HttpGet("tutor")]
        public async Task<IActionResult> TutorList()
        {
            var tutor = await db.NonVisitingTutor(User);
            if (tutor == null) return NotNonVisiting();
            return Ok(await db.Makeups(db.MakeupClasses.Where(m => m.TutorId == tutor.TutorId), null));
        }

        /// <summary>Attendance of the make-up itself; Present/Late completes the missed topics.</summary>
        [Authorize(Roles = "Tutor")]
        [HttpPut("tutor/{id}/attendance")]
        public async Task<IActionResult> Attendance(int id, [FromBody] MarkMakeupAttendanceDto dto)
        {
            var tutor = await db.NonVisitingTutor(User);
            if (tutor == null) return NotNonVisiting();

            var makeup = await db.MakeupClasses.Include(m => m.Students)
                .FirstOrDefaultAsync(m => m.MakeupClassId == id && m.TutorId == tutor.TutorId);
            if (makeup == null) return NotFound(new { message = "Make-up class not found." });
            if (makeup.Status == "Cancelled") return BadRequest(new { message = "This class was cancelled." });
            if (makeup.ClassDate > PakistanTime.Today())
                return BadRequest(new { message = "Attendance can be marked on or after the class date." });

            var required = makeup.Students.Where(s => s.InvitationStatus != "Rejected").ToList();
            var entries = dto.Attendance ?? new();
            if (entries.Count != required.Count ||
                !entries.Select(e => e.StudentId).ToHashSet().SetEquals(required.Select(s => s.StudentId)))
                return BadRequest(new { message = "Mark attendance exactly once for every student in this class." });
            if (entries.Any(e => AttendanceRules.NormalizeStatus(e.Status) == null))
                return BadRequest(new { message = "Attendance must be Present, Absent, Late or Excused." });

            foreach (var student in required)
                student.AttendanceStatus = AttendanceRules.NormalizeStatus(
                    entries.First(e => e.StudentId == student.StudentId).Status);

            await using var transaction = await db.Database.BeginTransactionAsync();
            makeup.Status = "Completed";
            await db.SetRoomBookingStatus(makeup, "Completed");
            await db.SaveChangesAsync();
            await db.ReleaseUnneededMakeups(makeup.CourseId, required.Select(s => s.StudentId).ToList());
            await transaction.CommitAsync();

            return Ok(new { message = "Make-up attendance saved." });
        }

        [Authorize(Roles = "Tutor")]
        [HttpPut("tutor/{id}/cancel")]
        public async Task<IActionResult> Cancel(int id)
        {
            var tutor = await db.NonVisitingTutor(User);
            if (tutor == null) return NotNonVisiting();

            var makeup = await db.MakeupClasses.Include(m => m.Students)
                .FirstOrDefaultAsync(m => m.MakeupClassId == id && m.TutorId == tutor.TutorId);
            if (makeup == null) return NotFound(new { message = "Make-up class not found." });
            if (makeup.Status != "Scheduled")
                return BadRequest(new { message = "Only scheduled classes can be cancelled." });

            makeup.Status = "Cancelled";
            await db.SetRoomBookingStatus(makeup, "Cancelled");
            await db.NotifyStudentsAndParents(
                makeup.Students.Where(s => s.InvitationStatus != "Rejected").Select(s => s.StudentId),
                "MakeupCancelled", "Make-up class cancelled",
                $"The make-up class on {makeup.ClassDate:dd MMM yyyy} at {makeup.StartTime:HH\\:mm} was cancelled by the tutor.",
                makeup.MakeupClassId);
            await db.SaveChangesAsync();
            return Ok(new { message = "Make-up class cancelled." });
        }

        // ------------------------------------------------ Viewing

        [Authorize(Roles = "Student")]
        [HttpGet("student")]
        public async Task<IActionResult> StudentList()
        {
            var userId = User.UserId();
            var ids = await db.Students.Where(s => s.UserId == userId).Select(s => s.StudentId).ToListAsync();
            return Ok(await db.Makeups(
                db.MakeupClasses.Where(m => m.Students.Any(s => ids.Contains(s.StudentId))), ids));
        }

        [Authorize(Roles = "Parent")]
        [HttpGet("parent/children/{studentId}")]
        public async Task<IActionResult> ChildList(int studentId)
        {
            if (!(await db.ChildIds(User.UserId() ?? 0)).Contains(studentId))
                return StatusCode(403, new { message = "This student does not belong to you." });
            return Ok(await db.Makeups(
                db.MakeupClasses.Where(m => m.Students.Any(s => s.StudentId == studentId)),
                new[] { studentId }));
        }

        /// <summary>Opened from a notification. Owning tutor, invited student or their parent only.</summary>
        [Authorize(Roles = "Tutor,Student,Parent")]
        [HttpGet("{id}")]
        public async Task<IActionResult> Details(int id)
        {
            var userId = User.UserId() ?? 0;
            var query = db.MakeupClasses.Where(m => m.MakeupClassId == id);
            List<int>? viewer = null;

            if (User.IsInRole("Tutor"))
            {
                query = query.Where(m => db.Tutors.Any(t => t.TutorId == m.TutorId && t.UserId == userId));
            }
            else
            {
                viewer = User.IsInRole("Parent")
                    ? await db.ChildIds(userId)
                    : await db.Students.Where(s => s.UserId == userId).Select(s => s.StudentId).ToListAsync();
                query = query.Where(m => m.Students.Any(s => viewer.Contains(s.StudentId)));
            }

            var result = await db.Makeups(query, viewer);
            return result.Count == 0 ? NotFound(new { message = "Make-up class not found." }) : Ok(result[0]);
        }
    }
}