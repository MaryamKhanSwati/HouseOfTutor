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
        public async Task<IActionResult> Rooms([FromQuery] DateOnly? date, [FromQuery] TimeOnly? start,
            [FromQuery] TimeOnly? end)
        {
            if (await db.NonVisitingTutor(User) == null) return NotNonVisiting();
            var rooms = await db.LtRooms.AsNoTracking().Where(r => r.Status == "Active")
                .OrderBy(r => r.RoomName).ToListAsync();
            // With a date and time: only rooms that can still be booked then.
            if (date != null && start != null && end != null)
            {
                var free = new List<LtRoom>();
                foreach (var room in rooms)
                    if (await db.RoomProblem(room, date.Value, start.Value, end.Value) == null) free.Add(room);
                rooms = free;
            }
            return Ok(rooms.Select(r => new { r.LtRoomId, r.RoomName }));
        }

        /// <summary>Times in the next 30 days when the tutor and all these students are free.</summary>
        [Authorize(Roles = "Tutor")]
        [HttpGet("tutor/slots")]
        public async Task<IActionResult> Slots([FromQuery] List<int> studentIds)
        {
            var tutor = await db.ApprovedTutor(User);
            if (tutor == null) return NotApproved();
            studentIds = studentIds.Distinct().ToList();
            if (studentIds.Count == 0) return BadRequest(new { message = "Select at least one student." });

            // Free times are only shown for the tutor's own students.
            var own = await db.StudyGroupMembers
                .Where(m => m.StudyGroup.TutorId == tutor.TutorId && studentIds.Contains(m.StudentId))
                .Select(m => m.StudentId)
                .Union(db.Requests.Where(r => r.TutorId == tutor.TutorId && r.StudentId != null
                        && studentIds.Contains(r.StudentId.Value) && (r.Status == "Accepted" || r.Status == "Complete"))
                    .Select(r => r.StudentId!.Value))
                .ToListAsync();
            if (studentIds.Except(own).Any())
                return NotFound(new { message = "A selected student is not one of your students." });
            return Ok(await db.FreeMakeupSlots(tutor.TutorId, studentIds));
        }

        // One-to-one: students this tutor teaches alone, by course. Open to Visiting tutors too.
        [Authorize(Roles = "Tutor")]
        [HttpGet("tutor/students")]
        public async Task<IActionResult> Students()
        {
            var tutor = await db.ApprovedTutor(User);
            if (tutor == null) return NotApproved();
            var rows = await (
                from r in db.OneToOneClasses()
                join c in db.Courses on r.CourseId equals c.CourseId
                join s in db.Students on r.StudentId equals s.StudentId
                join u in db.Users on s.UserId equals u.UserId
                where r.TutorId == tutor.TutorId && (r.Status == "Accepted" || r.Status == "Complete")
                select new { c.CourseId, c.CourseTitle, s.StudentId, StudentName = u.FullName }).Distinct().ToListAsync();
            return Ok(new
            {
                canBookRoom = tutor.TeachingMode == "Non-Visiting",
                students = rows.OrderBy(r => r.StudentName).ThenBy(r => r.CourseTitle)
            });
        }

        [Authorize(Roles = "Tutor")]
        [HttpGet("tutor/students/{studentId:int}/courses/{courseId:int}/left-topics")]
        public async Task<IActionResult> LeftTopics(int studentId, int courseId)
        {
            var tutor = await db.ApprovedTutor(User);
            if (tutor == null) return NotApproved();
            if (!await Teaches(tutor.TutorId, studentId, courseId))
                return NotFound(new { message = "You do not teach this student this course one-to-one." });
            return Ok(await db.LeftTopics(studentId, courseId));
        }

        private ObjectResult NotApproved() => StatusCode(403,
            new { message = "Make-up classes are only available to approved tutors." });

        private Task<bool> Teaches(int tutorId, int studentId, int courseId) =>
            db.OneToOneClasses().AnyAsync(r => r.TutorId == tutorId && r.StudentId == studentId
                && r.CourseId == courseId && (r.Status == "Accepted" || r.Status == "Complete"));

        /// <summary>Step 4: create and schedule, then notify students and parents.</summary>
        [Authorize(Roles = "Tutor")]
        [HttpPost("tutor")]
        public async Task<IActionResult> Create([FromBody] CreateMakeupClassDto dto)
        {
            bool single = dto.StudentId != null; // one student instead of a study group
            var tutor = single ? await db.ApprovedTutor(User) : await db.NonVisitingTutor(User);
            if (tutor == null) return single ? NotApproved() : NotNonVisiting();
            if (single && dto.LtRoomId != null && tutor.TeachingMode != "Non-Visiting")
                return BadRequest(new { message = "LT rooms can only be booked by Non-Visiting tutors." });

            var topicIds = dto.TopicIds?.Distinct().ToList() ?? new();
            var studentIds = single
                ? new List<int> { dto.StudentId!.Value }
                : dto.StudentIds?.Distinct().ToList() ?? new();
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

                StudyGroup? group = null;
                int courseId;
                List<MissedTopic> outstanding;
                if (single)
                {
                    courseId = dto.CourseId ?? 0;
                    if (!await Teaches(tutor.TutorId, studentIds[0], courseId))
                        return NotFound(new { message = "You do not teach this student this course one-to-one." });
                    outstanding = (await db.LeftTopics(studentIds[0], courseId)).Select(t => new MissedTopic(
                        studentIds[0], 0, t.TopicId, t.MissedOn,
                        t.State == "MakeupScheduled" ? t.State : "Pending", t.MakeupClassId)).ToList();
                }
                else
                {
                    group = await OwnGroup(dto.StudyGroupId ?? 0, tutor.TutorId);
                    if (group == null) return NotFound(new { message = "Study group not found." });
                    courseId = group.CourseId;
                    outstanding = await Outstanding(group);
                }

                var missed = outstanding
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
                if (clash == null && single)
                    clash = await db.OneToOneClash(tutor.TutorId, studentIds[0], dto.ClassDate, dto.StartTime, dto.EndTime);
                if (clash != null) return Conflict(new { message = clash });

                if (await db.StudentMakeupClash(studentIds, dto.ClassDate, dto.StartTime, dto.EndTime))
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
                    CourseId = courseId,
                    StudyGroupId = group?.StudyGroupId,
                    StudentId = dto.StudentId,
                    // The booking whose course fee will include this class.
                    RequestGroupId = !single ? null : await db.OneToOneClasses()
                        .Where(r => r.TutorId == tutor.TutorId && r.StudentId == dto.StudentId && r.CourseId == courseId
                                    && (r.Status == "Accepted" || r.Status == "Complete"))
                        .OrderByDescending(r => r.Status == "Accepted").ThenByDescending(r => r.RequestId)
                        .Select(r => r.RequestGroupId).FirstOrDefaultAsync(),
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

                if (room != null) db.LtRoomBookings.Add(RoomBooking(makeup, room));
                await db.SaveChangesAsync();

                var courseTitle = await db.Courses.Where(c => c.CourseId == courseId)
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
            catch (Exception ex) when (Collided(ex))
            {
                return Conflict(new { message = "Another change happened at the same time. Please try again." });
            }
        }

        // ------------------------------------------------ Managing (tutor)

        [Authorize(Roles = "Tutor")]
        [HttpGet("tutor")]
        public async Task<IActionResult> TutorList()
        {
            var tutor = await db.ApprovedTutor(User);
            if (tutor == null) return NotApproved();
            return Ok(await db.Makeups(db.MakeupClasses.Where(m => m.TutorId == tutor.TutorId), null));
        }

        /// <summary>Attendance of the make-up itself; Present/Late completes the missed topics.</summary>
        [Authorize(Roles = "Tutor")]
        [HttpPut("tutor/{id}/attendance")]
        public async Task<IActionResult> Attendance(int id, [FromBody] MarkMakeupAttendanceDto dto)
        {
            var tutor = await db.ApprovedTutor(User);
            if (tutor == null) return NotApproved();

            try
            {
                return await SaveAttendance(id, tutor.TutorId, dto);
            }
            catch (Exception ex) when (Collided(ex))
            {
                return Conflict(new { message = "Another change happened at the same time. Please try again." });
            }
        }

        private static bool Collided(Exception ex) => ex is DbUpdateException || ex.InnerException is DbUpdateException
            || (ex.InnerException?.Message ?? ex.Message).Contains("deadlock", StringComparison.OrdinalIgnoreCase);

        private async Task<IActionResult> SaveAttendance(int id, int tutorId, MarkMakeupAttendanceDto dto)
        {
            // Serializable: a double tap or an ending group cannot bill the class twice.
            await using var transaction = await db.Database.BeginTransactionAsync(IsolationLevel.Serializable);
            var makeup = await db.MakeupClasses.Include(m => m.Students)
                .FirstOrDefaultAsync(m => m.MakeupClassId == id && m.TutorId == tutorId);
            if (makeup == null) return NotFound(new { message = "Make-up class not found." });
            if (makeup.Status == "Cancelled") return BadRequest(new { message = "This class was cancelled." });
            if (makeup.Students.Any(s => s.GroupFeeId != null))
                return Conflict(new { message = "This class is already in a group fee, so its attendance cannot be changed." });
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

            // Priced once, when it is held. Make-ups completed before prices existed stay free of charge.
            bool firstSave = makeup.Status == "Scheduled";
            if (firstSave) makeup.SessionPrice = await db.MakeupPrice(makeup);
            makeup.Status = "Completed";
            await db.SetRoomBookingStatus(makeup, "Completed");
            if (firstSave) await db.AddToClosedCourseFee(makeup);
            await db.SaveChangesAsync();
            await BillEndedGroup(makeup);
            await db.ReleaseUnneededMakeups(makeup.CourseId, required.Select(s => s.StudentId).ToList());
            await transaction.CommitAsync();

            return Ok(new { message = "Make-up attendance saved." });
        }

        /// <summary>Ending a group bills its classes; a make-up held after that is billed on its own.</summary>
        private async Task BillEndedGroup(MakeupClass makeup)
        {
            if (makeup.StudyGroupId == null || makeup.SessionPrice == null) return;
            var group = await db.StudyGroups.FirstAsync(g => g.StudyGroupId == makeup.StudyGroupId);
            if (group.Status != "Completed" && group.Status != "Cancelled") return;

            var lines = (await db.UnbilledGroupLines(group.StudyGroupId))
                .Where(l => l.MakeupClassId == makeup.MakeupClassId).ToList();
            foreach (var line in lines)
            {
                await db.BillGroupLines(group, line.StudentId, new List<GroupBilling.Line> { line });
                await db.NotifyStudentsAndParents(new[] { line.StudentId }, "GroupFeeCreated", "Make-up class fee",
                    $"Fee to pay for the {group.GroupName} make-up class on {makeup.ClassDate:dd MMM yyyy}: Rs. {line.Share:#,##0.##}.",
                    makeup.MakeupClassId);
            }
            await db.SaveChangesAsync();
        }

        /// <summary>Moves a scheduled make-up class to another LT room, or to none.</summary>
        [Authorize(Roles = "Tutor")]
        [HttpPut("tutor/{id}/room")]
        public async Task<IActionResult> ChangeRoom(int id, [FromBody] ChangeMakeupRoomDto dto)
        {
            var tutor = await db.NonVisitingTutor(User);
            if (tutor == null)
                return StatusCode(403, new { message = "LT rooms can only be booked by Non-Visiting tutors." });

            try
            {
                // Serializable: two tutors cannot both take the last place in a room.
                await using var transaction = await db.Database.BeginTransactionAsync(IsolationLevel.Serializable);
                var makeup = await db.MakeupClasses.Include(m => m.Students)
                    .FirstOrDefaultAsync(m => m.MakeupClassId == id && m.TutorId == tutor.TutorId);
                if (makeup == null) return NotFound(new { message = "Make-up class not found." });
                if (makeup.Status != "Scheduled")
                    return BadRequest(new { message = "Only the room of a scheduled class can be changed." });

                var bookings = await db.RoomBookings(makeup);
                if (bookings.FirstOrDefault()?.LtRoomId == dto.LtRoomId)
                    return BadRequest(new { message = "This class already uses that room." });

                LtRoom? room = null;
                if (dto.LtRoomId != null)
                {
                    room = await db.LtRooms.FirstOrDefaultAsync(r => r.LtRoomId == dto.LtRoomId);
                    if (room == null) return BadRequest(new { message = "LT room not found." });
                    var problem = await db.RoomProblem(room, makeup.ClassDate, makeup.StartTime, makeup.EndTime);
                    if (problem != null) return Conflict(new { message = problem });
                }

                bookings.ForEach(b => b.Status = "Cancelled");
                if (room != null) db.LtRoomBookings.Add(RoomBooking(makeup, room));
                await db.NotifyStudentsAndParents(
                    makeup.Students.Where(s => s.InvitationStatus != "Rejected").Select(s => s.StudentId),
                    "MakeupRoomChanged", "Make-up class room changed",
                    $"The make-up class on {makeup.ClassDate:dd MMM yyyy} at {makeup.StartTime:HH\\:mm} "
                    + (room == null ? "no longer has a room. Your tutor will tell you where it is held."
                                    : $"is now in {room.RoomName}."),
                    makeup.MakeupClassId, $"{DateTime.UtcNow:yyyyMMddHHmmssfff}");
                await db.SaveChangesAsync();
                await transaction.CommitAsync();
                return Ok(new { message = "Room changed and students notified.", roomName = room?.RoomName });
            }
            catch (Exception ex) when (Collided(ex))
            {
                return Conflict(new { message = "Another change happened at the same time. Please try again." });
            }
        }

        private static LtRoomBooking RoomBooking(MakeupClass makeup, LtRoom room) => new()
        {
            LtRoomId = room.LtRoomId,
            TutorId = makeup.TutorId,
            CourseId = makeup.CourseId,
            StudyGroupId = makeup.StudyGroupId,
            StudentId = makeup.StudentId,
            Day = makeup.ClassDate.DayOfWeek.ToString(),
            StartTime = makeup.StartTime,
            EndTime = makeup.EndTime,
            ClassDate = makeup.ClassDate,
            Status = "Booked",
            CreatedDate = PakistanTime.Now()
        };

        [Authorize(Roles = "Tutor")]
        [HttpPut("tutor/{id}/cancel")]
        public async Task<IActionResult> Cancel(int id)
        {
            var tutor = await db.ApprovedTutor(User);
            if (tutor == null) return NotApproved();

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