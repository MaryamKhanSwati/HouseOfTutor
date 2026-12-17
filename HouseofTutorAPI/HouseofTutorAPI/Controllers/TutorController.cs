using Azure.Core;
using HouseofTutorAPI.Models;
using HouseofTutorAPI.Services;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using System.ComponentModel.DataAnnotations;
using System.Security.Claims;
using System.Threading.Channels;
using static System.Runtime.InteropServices.JavaScript.JSType;
using Request = HouseofTutorAPI.Models.Request;

namespace HouseofTutorAPI.Controllers
{
    [Route("api/[controller]")]
    [ApiController]
    [Authorize]
    public class TutorController : ControllerBase
    {
        private readonly HouseofTutorDbContext db;

        private readonly IWebHostEnvironment _environment;
        private readonly CourseLeaveService _courseLeaveService;

        public object env { get; private set; }

        public TutorController(
            HouseofTutorDbContext _db,
            IWebHostEnvironment env,
            CourseLeaveService courseLeaveService)
        {
            db = _db;
            _environment = env;
            _courseLeaveService = courseLeaveService;
        }

        [Authorize]
        [HttpPost("save-schedule")]
        public async Task<IActionResult> SaveSchedule([FromBody] SaveScheduleDto dto)
        {
            if (dto == null)
            {
                return BadRequest(new
                {
                    message = "No data provided"
                });
            }

            var userIdClaim =
                User.FindFirst(ClaimTypes.NameIdentifier);

            if (userIdClaim == null)
            {
                return Unauthorized(new
                {
                    message = "Invalid token"
                });
            }

            int userId = int.Parse(userIdClaim.Value);

            var tutor = await db.Tutors
                .FirstOrDefaultAsync(t =>
                    t.UserId == userId);

            if (tutor == null)
            {
                return NotFound(new
                {
                    message = "Tutor not found"
                });
            }

            // ====================================================
            // REMOVE OLD SCHEDULES
            // ====================================================
            var oldSchedules = await db.Schedules
                .Where(s => s.TutorId == tutor.TutorId)
                .ToListAsync();

            if (oldSchedules.Any())
            {
                db.Schedules.RemoveRange(oldSchedules);
                await db.SaveChangesAsync();
            }

            // ====================================================
            // VALIDATION
            // ====================================================
            if (dto.Slots == null || dto.Slots.Count == 0)
            {
                return BadRequest(new
                {
                    message = "Please select schedule slots"
                });
            }

            var newSchedules = new List<Schedule>();

            // ====================================================
            // SHORT TIME (SPECIFIC)
            // ====================================================
            if (dto.TeachType?.ToLower() == "specific")
            {
                if (dto.StartDate == null || dto.EndDate == null)
                {
                    return BadRequest(new
                    {
                        message = "Start date and End date required"
                    });
                }

                foreach (var slot in dto.Slots)
                {
                    newSchedules.Add(new Schedule
                    {
                        TutorId = tutor.TutorId,

                        Day = slot.Day.Trim(),
                        Time = slot.Time.Trim(),

                        StartDate = dto.StartDate,
                        EndDate = dto.EndDate,

                        Type = "Short Time"
                    });
                }
            }

            // ====================================================
            // LONG TIME
            // ====================================================
            else
            {
                foreach (var slot in dto.Slots)
                {
                    newSchedules.Add(new Schedule
                    {
                        TutorId = tutor.TutorId,

                        Day = slot.Day.Trim(),
                        Time = slot.Time.Trim(),

                        StartDate = null,
                        EndDate = null,

                        Type = "Long Time"
                    });
                }
            }

            // ====================================================
            // SAVE NEW SCHEDULE
            // ====================================================
            await db.Schedules.AddRangeAsync(newSchedules);

            await db.SaveChangesAsync();

            return Ok(new
            {
                message = "Schedule updated successfully",
                total = newSchedules.Count
            });
        }

        [Authorize]
        [HttpGet("get-schedule")]
        public async Task<IActionResult> GetSchedule()
        {
            var userIdClaim =
                User.FindFirst(ClaimTypes.NameIdentifier);

            if (userIdClaim == null)
            {
                return Unauthorized(new { message = "Invalid token" });
            }

            int userId = int.Parse(userIdClaim.Value);

            var tutor = await db.Tutors
                .FirstOrDefaultAsync(t => t.UserId == userId);

            if (tutor == null)
            {
                return NotFound(new { message = "Tutor not found" });
            }

            // =========================================
            // FETCH SCHEDULES
            // =========================================
            var schedules = await db.Schedules
                .Where(s => s.TutorId == tutor.TutorId)
                .ToListAsync();

            // =========================================
            // FETCH ACCEPTED REQUESTS FOR THIS TUTOR
            // =========================================
            var requests = await db.Requests
                .Where(r =>
                    r.TutorId == tutor.TutorId &&
                    r.Status == "Accepted")
                .ToListAsync();

            // =========================================
            // HELPER: strip leading "Day, " prefix
            // from request Time if present.
            //
            // DB stores Time as e.g. "Fri, 10:00-11:00 am"
            // but Schedule stores "10:00-11:00 am"
            // So we normalise by dropping everything up to
            // and including the first ", " in the time string.
            // =========================================
            static string NormalizeTime(string raw)
            {
                if (string.IsNullOrWhiteSpace(raw))
                    return "";

                var trimmed = raw.Trim();

                // If the string contains ", " assume the part
                // before it is a day prefix — drop it.
                var commaIdx = trimmed.IndexOf(", ");
                if (commaIdx >= 0)
                    trimmed = trimmed.Substring(commaIdx + 2).Trim();

                return trimmed.ToLower();
            }

            // =========================================
            // BUILD RESULT WITH slot_status
            // =========================================
            var result = schedules.Select(schedule =>
            {
                var scheduleDay = (schedule.Day ?? "").Trim().ToLower();
                var scheduleTime = (schedule.Time ?? "").Trim().ToLower();

                // Match by day + normalised time
                var classRequest = requests.FirstOrDefault(r =>
                    (r.Day ?? "").Trim().ToLower() == scheduleDay
                    &&
                    NormalizeTime(r.Time) == scheduleTime
                );

                // =====================================
                // DETERMINE SLOT STATUS
                // green  = no accepted class on this slot
                // red    = Normal class booked
                // yellow = Pre/Reschedule booked
                // =====================================
                string slotStatus = "green";

                if (classRequest != null)
                {
                    var rType = (classRequest.RequestType ?? "").Trim();

                    if (
                        rType.Equals("Preschedule",
                            StringComparison.OrdinalIgnoreCase) ||
                        rType.Equals("Reschedule",
                            StringComparison.OrdinalIgnoreCase)
                    )
                    {
                        slotStatus = "yellow";
                    }
                    else
                    {
                        // "Normal" or any other accepted type → red
                        slotStatus = "red";
                    }
                }

                return new
                {
                    schedule_id = schedule.ScheduleId,
                    day = schedule.Day,
                    time = schedule.Time,
                    start_date = schedule.StartDate,
                    end_date = schedule.EndDate,
                    type = schedule.Type,
                    slot_status = slotStatus,
                    request_type = classRequest?.RequestType,
                    request_id = classRequest?.RequestId
                };
            });

            return Ok(result);
        }

        //Tutor get Student Classes Request which are pending only

        [Authorize]
        [HttpGet("my-requests")]
        public async Task<IActionResult> GetMyRequests()
        {
            try
            {
                // STEP 1: Get logged-in user
                var userIdClaim = User.FindFirst(ClaimTypes.NameIdentifier);

                if (userIdClaim == null ||
                    !int.TryParse(userIdClaim.Value, out int userId))
                {
                    return Unauthorized(new
                    {
                        success = false,
                        message = "Invalid token."
                    });
                }

                // STEP 2: Find tutor
                var tutor = await db.Tutors
                    .FirstOrDefaultAsync(t => t.UserId == userId);

                if (tutor == null)
                {
                    return NotFound(new
                    {
                        success = false,
                        message = "Tutor not found."
                    });
                }

                // STEP 3: Fetch pending requests and their course plans
                // LEFT JOIN is used because Normal requests do not have
                // a record in Request_Course_Plan.

                var requests = await (
                    from r in db.Requests

                    join p in db.RequestCoursePlans
                        on r.RequestGroupId equals (int?)p.RequestGroupId
                        into planGroup

                    from plan in planGroup.DefaultIfEmpty()

                    where r.TutorId == tutor.TutorId
                          && r.Status == "Pending"

                    orderby r.RequestDate descending

                    select new
                    {
                        // ---------------------------------
                        // REQUEST INFORMATION
                        // ---------------------------------

                        request_id = r.RequestId,

                        request_group_id = r.RequestGroupId,

                        request_date = r.RequestDate,

                        class_date = r.ClassDate,

                        day = r.Day,

                        time = r.Time,

                        request_type = r.RequestType,

                        status = r.Status,

                        parent_request_id = r.ParentRequestId,

                        tutor_sequence = r.TutorSequence,

                        response_deadline = r.ResponseDeadline,

                        // ---------------------------------
                        // STUDENT INFORMATION
                        // ---------------------------------

                        student_id = r.Student.StudentId,

                        student_name = r.Student.User.FullName,

                        student_email = r.Student.User.Email,

                        student_phone = r.Student.User.Phone,

                        // ---------------------------------
                        // COURSE INFORMATION
                        // ---------------------------------

                        course_id = r.CourseId,

                        course_name = r.Course.CourseTitle,

                        standard_duration_weeks =
                            r.Course.StandardDurationWeeks,

                        standard_classes_per_week =
                            r.Course.StandardClassesPerWeek,

                        // ---------------------------------
                        // LEARNING INFORMATION
                        // ---------------------------------

                        learning_mode = r.LearningMode,

                        learning_duration = r.LearningDuration,

                        learning_duration_unit = r.LearningDurationUnit,

                        // ---------------------------------
                        // STUDENT'S SELECTED WEEKLY SLOTS
                        // (1, 2 or 4 slots according to
                        // the enrolled course plan)
                        // ---------------------------------

                        slots = db.RequestSlots
                            .Where(s => s.RequestId == r.RequestId)
                            .OrderBy(s => s.RequestSlotId)
                            .Select(s => new
                            {
                                slot_id = s.RequestSlotId,

                                day = s.Day,

                                start_time = s.StartTime,

                                end_time = s.EndTime
                            })
                            .ToList(),

                        // ---------------------------------
                        // COURSE PLAN INFORMATION
                        // ---------------------------------

                        has_course_plan = plan != null,

                        plan_type = plan == null
                            ? "Normal"
                            : plan.PlanType,

                        original_duration_weeks = plan == null
                            ? (int?)null
                            : plan.OriginalDurationWeeks,

                        original_classes_per_week = plan == null
                            ? (int?)null
                            : plan.OriginalClassesPerWeek,

                        requested_duration_weeks = plan == null
                            ? (int?)null
                            : plan.RequestedDurationWeeks,

                        requested_classes_per_week = plan == null
                            ? (int?)null
                            : plan.RequestedClassesPerWeek,

                        total_classes = plan == null
                            ? (int?)null
                            : plan.TotalClasses,

                        plan_start_date = plan == null
                            ? (DateOnly?)null
                            : plan.StartDate,

                        target_end_date = plan == null
                            ? (DateOnly?)null
                            : plan.TargetEndDate,

                        plan_status = plan == null
                            ? null
                            : plan.Status,

                        tutor_remarks = plan == null
                            ? null
                            : plan.TutorRemarks,

                        approved_date = plan == null
                            ? (DateTime?)null
                            : plan.ApprovedDate,

                        approved_by_tutor_id = plan == null
                            ? (int?)null
                            : plan.ApprovedByTutorId,

                        class_duration_minutes = plan == null
                            ? (int?)null
                            : plan.ClassDurationMinutes,

                        plan_created_date = plan == null
                            ? (DateTime?)null
                            : plan.CreatedDate
                    }
                ).ToListAsync();

                // STEP 4: Return response
                return Ok(new
                {
                    success = true,

                    message = "Pending requests fetched successfully.",

                    tutor_id = tutor.TutorId,

                    total_requests = requests.Count,

                    data = requests
                });
            }
            catch (Exception ex)
            {
                return StatusCode(500, new
                {
                    success = false,

                    message = "Error while fetching tutor requests.",

                    error = ex.InnerException?.Message ?? ex.Message
                });
            }
        }

        [Authorize]
        [HttpPut("accept-request/{id}")]
        public async Task<IActionResult> AcceptRequest(int id)
        {
            using var transaction =
                await db.Database.BeginTransactionAsync();

            try
            {
                var (request, error) = await GetOwnPendingRequest(id);

                if (error != null)
                    return error;

                request = request!;

                RequestCoursePlan? plan = null;

                RequestGroup? group = null;

                if (request.RequestGroupId.HasValue)
                {
                    group = await db.RequestGroups
                        .FirstOrDefaultAsync(g =>
                            g.RequestGroupId ==
                            request.RequestGroupId.Value);

                    if (group != null)
                    {
                        plan = await db.RequestCoursePlans
                            .FirstOrDefaultAsync(p =>
                                p.RequestGroupId == group.RequestGroupId);
                    }
                }

                // =====================================================
                // NORMAL AND ACCELERATED COURSE PLANS
                // =====================================================

                if (plan != null)
                {
                    if (group == null ||
                        !request.StudentId.HasValue ||
                        !request.TutorId.HasValue ||
                        !request.CourseId.HasValue)
                    {
                        return BadRequest(new
                        {
                            message = "Request information is incomplete."
                        });
                    }

                    if (!plan.StartDate.HasValue ||
                        plan.RequestedDurationWeeks <= 0 ||
                        plan.RequestedClassesPerWeek <= 0)
                    {
                        return BadRequest(new
                        {
                            message = "Course plan information is incomplete."
                        });
                    }

                    // Calculate required classes
                    int requiredClasses =
                        plan.RequestedDurationWeeks *
                        plan.RequestedClassesPerWeek;

                    if (requiredClasses != plan.TotalClasses)
                    {
                        return BadRequest(new
                        {
                            message = "Course plan total classes do not match."
                        });
                    }

                    // =================================================
                    // STEP 1: GET TUTOR AND STUDENT SCHEDULES
                    // =================================================

                    var tutorSchedules = await db.Schedules
                        .Where(s => s.TutorId == request.TutorId)
                        .ToListAsync();

                    var studentSchedules = await db.StudentSchedules
                        .Where(s => s.StudentId == request.StudentId)
                        .ToListAsync();

                    // =================================================
                    // STEP 2: FIND COMMON WEEKLY SLOTS
                    // =================================================

                    var commonSlots = (
                        from tutorSlot in tutorSchedules

                        from studentSlot in studentSchedules

                        where
                            !string.IsNullOrWhiteSpace(tutorSlot.Day) &&

                            !string.IsNullOrWhiteSpace(studentSlot.Day) &&

                            !string.IsNullOrWhiteSpace(tutorSlot.Time) &&

                            !string.IsNullOrWhiteSpace(studentSlot.Time) &&

                            NormalizePlanDay(tutorSlot.Day) ==
                            NormalizePlanDay(studentSlot.Day) &&

                            NormalizePlanTime(tutorSlot.Time) ==
                            NormalizePlanTime(studentSlot.Time)

                        select new
                        {
                            Day = tutorSlot.Day!,

                            Time = tutorSlot.Time!,

                            TutorStartDate = tutorSlot.StartDate,

                            TutorEndDate = tutorSlot.EndDate,

                            StudentStartDate = studentSlot.StartDate,

                            StudentEndDate = studentSlot.EndDate
                        }
                    )
                    .GroupBy(x =>
                        NormalizePlanDay(x.Day) + "|" +
                        NormalizePlanTime(x.Time))
                    .Select(g => g.First())
                    .ToList();

                    // =================================================
                    // STEP 3: CHECK REQUIRED WEEKLY SLOTS
                    // =================================================

                    if (commonSlots.Count <
                        plan.RequestedClassesPerWeek)
                    {
                        return BadRequest(new
                        {
                            message = "Tutor and student do not have enough common weekly slots.",

                            required_slots_per_week =
                                plan.RequestedClassesPerWeek,

                            available_common_slots =
                                commonSlots.Count
                        });
                    }

                    // =================================================
                    // STEP 4: USE THE STUDENT'S SELECTED WEEKLY SLOTS
                    //
                    // The student selected the FINAL weekly slots
                    // (exactly plan.RequestedClassesPerWeek) when
                    // sending the request. They are stored in the
                    // Request_Slot table. For legacy requests
                    // without stored slots the old behaviour is
                    // kept: prioritise the request's single slot
                    // and auto-fill the remaining common slots.
                    // =================================================

                    var storedSlots = await db.RequestSlots
                        .Where(s => s.RequestId == request.RequestId)
                        .OrderBy(s => s.RequestSlotId)
                        .ToListAsync();

                    var selectedSlots =
                        new List<(string Day, string Time)>();

                    if (storedSlots.Count > 0)
                    {
                        if (storedSlots.Count !=
                            plan.RequestedClassesPerWeek)
                        {
                            return BadRequest(new
                            {
                                message =
                                    "The student's selected slots do not match the plan's classes per week.",

                                required_slots_per_week =
                                    plan.RequestedClassesPerWeek,

                                stored_slots = storedSlots.Count
                            });
                        }

                        foreach (var storedSlot in storedSlots)
                        {
                            // Each stored slot must still be a
                            // common free slot of tutor + student.

                            string? matchedDay = null;

                            string? matchedTime = null;

                            foreach (var commonSlot in commonSlots)
                            {
                                if (NormalizePlanDay(commonSlot.Day) !=
                                    NormalizePlanDay(storedSlot.Day))
                                {
                                    continue;
                                }

                                if (!TryParsePlanTimeRange(
                                        commonSlot.Time,
                                        out TimeSpan commonStartTime,
                                        out TimeSpan commonEndTime))
                                {
                                    continue;
                                }

                                if (TimeOnly.FromTimeSpan(commonStartTime) ==
                                    storedSlot.StartTime &&
                                    TimeOnly.FromTimeSpan(commonEndTime) ==
                                    storedSlot.EndTime)
                                {
                                    matchedDay = commonSlot.Day;

                                    matchedTime = commonSlot.Time;

                                    break;
                                }
                            }

                            if (matchedDay == null ||
                                matchedTime == null)
                            {
                                return BadRequest(new
                                {
                                    message =
                                        "One of the student's selected slots is no longer a common free slot. A new request is required.",

                                    slot_day = storedSlot.Day,

                                    slot_start = storedSlot.StartTime,

                                    slot_end = storedSlot.EndTime
                                });
                            }

                            selectedSlots.Add(
                                (matchedDay, matchedTime));
                        }
                    }
                    else
                    {
                        // =================================================
                        // LEGACY FALLBACK: PRIORITIZE STUDENT'S ONE SLOT
                        // =================================================

                        selectedSlots = commonSlots
                            .OrderByDescending(s =>
                                NormalizePlanDay(s.Day) ==
                                NormalizePlanDay(request.Day) &&

                                NormalizePlanTime(s.Time) ==
                                NormalizePlanTime(request.Time))
                            .Take(plan.RequestedClassesPerWeek)
                            .Select(s => (s.Day, s.Time))
                            .ToList();

                        bool requestedSlotExists = selectedSlots.Any(s =>
                            NormalizePlanDay(s.Day) ==
                            NormalizePlanDay(request.Day) &&

                            NormalizePlanTime(s.Time) ==
                            NormalizePlanTime(request.Time));

                        if (!requestedSlotExists)
                        {
                            return BadRequest(new
                            {
                                message = "The student's selected day and time are not available in the common tutor/student schedule."
                            });
                        }
                    }

                    // =================================================
                    // STEP 5: GENERATE ALL COURSE CLASSES
                    // =================================================

                    var sessions =
    new List<(DateOnly Date, string Day, string Time)>();

                    DateOnly startDate = plan.StartDate.Value;

                    int generationLoopCount = 0;
                    int sessionAddCount = 0;

                    for (int week = 0;
                         week < plan.RequestedDurationWeeks;
                         week++)
                    {
                        foreach (var slot in selectedSlots)
                        {
                            generationLoopCount++;

                            DateOnly classDate = GetPlanDateForDay(
                                startDate.AddDays(week * 7),
                                slot.Day
                            );

                            // Keep your existing tutor schedule validation here.

                            // Keep your existing student schedule validation here.

                            // Keep your existing accepted-request conflict check here.

                            sessions.Add((
                                classDate,
                                slot.Day,
                                slot.Time
                            ));

                            sessionAddCount++;
                        }
                    }

                    if (sessions.Count != plan.TotalClasses)
                    {
                        return BadRequest(new
                        {
                            message = "Could not generate all required classes.",

                            plan_id = plan.PlanId,

                            requested_duration_weeks =
                                plan.RequestedDurationWeeks,

                            requested_classes_per_week =
                                plan.RequestedClassesPerWeek,

                            selected_slots_count =
                                selectedSlots.Count,

                            generation_loop_count =
                                generationLoopCount,

                            session_add_count =
                                sessionAddCount,

                            sessions_count =
                                sessions.Count,

                            expected_classes =
                                plan.TotalClasses
                        });
                    }
                    // =================================================
                    // STEP 6: VALIDATE TOTAL GENERATED CLASSES
                    // =================================================

                    if (sessions.Count != plan.TotalClasses)
                    {
                        return BadRequest(new
                        {
                            message = "Could not generate all required classes.",

                            plan_id = plan.PlanId,

                            request_group_id = plan.RequestGroupId,

                            plan_type = plan.PlanType,

                            original_duration_weeks =
                                plan.OriginalDurationWeeks,

                            original_classes_per_week =
                                plan.OriginalClassesPerWeek,

                            requested_duration_weeks =
                                plan.RequestedDurationWeeks,

                            requested_classes_per_week =
                                plan.RequestedClassesPerWeek,

                            total_classes = plan.TotalClasses,

                            calculated_expected_classes =
                                plan.RequestedDurationWeeks *
                                plan.RequestedClassesPerWeek,

                            common_slots_count = commonSlots.Count,

                            selected_slots_count = selectedSlots.Count,

                            selected_slots = selectedSlots.Select(s => new
                            {
                                day = s.Day,
                                time = s.Time
                            }).ToList(),

                            expected_classes = plan.TotalClasses,

                            generated_classes = sessions.Count
                        });
                    }

                    // =================================================
                    // STEP 7: SORT CLASSES BY DATE
                    // =================================================

                    sessions = sessions
                        .OrderBy(s => s.Date)
                        .ThenBy(s => NormalizePlanTime(s.Time))
                        .ToList();

                    // =================================================
                    // STEP 8: UPDATE FIRST REQUEST
                    // =================================================

                    var firstSession = sessions[0];

                    request.Status = "Accepted";

                    request.ResponseDeadline = null;

                    request.ClassDate = firstSession.Date;

                    request.Day = firstSession.Day;

                    request.Time = firstSession.Time;

                    request.RequestType = "Normal";

                    request.RequestDate = DateTime.Now;

                    // =================================================
                    // STEP 9: CREATE REMAINING CLASS REQUESTS
                    // =================================================

                    var additionalRequests = new List<Request>();

                    for (int i = 1; i < sessions.Count; i++)
                    {
                        var session = sessions[i];

                        additionalRequests.Add(new Request
                        {
                            StudentId = request.StudentId,

                            TutorId = request.TutorId,

                            CourseId = request.CourseId,

                            RequestDate = DateTime.Now,

                            Status = "Accepted",

                            Time = session.Time,

                            ClassDate = session.Date,

                            Day = session.Day,

                            RequestType = "Normal",

                            ParentRequestId = null,

                            LearningMode = request.LearningMode,

                            LearningDuration = request.LearningDuration,

                            LearningDurationUnit =
                                request.LearningDurationUnit,

                            RequestGroupId = request.RequestGroupId,

                            TutorSequence = request.TutorSequence,

                            ResponseDeadline = null
                        });
                    }

                    if (additionalRequests.Count > 0)
                    {
                        db.Requests.AddRange(additionalRequests);
                    }

                    // =================================================
                    // STEP 10: APPROVE COURSE PLAN
                    // =================================================

                    plan.TargetEndDate =
                        sessions.Max(s => s.Date);

                    plan.Status = "Approved";

                    plan.ApprovedDate = DateTime.Now;

                    plan.ApprovedByTutorId = request.TutorId.Value;

                    // Close request group
                    group.Status = "Accepted";

                    group.CurrentRequestId = request.RequestId;

                    // Cancel other tutors
                    var otherRequests = await db.Requests
                        .Where(r =>
                            r.RequestGroupId == group.RequestGroupId &&

                            r.RequestId != request.RequestId &&

                            (
                                r.Status == "Queued" ||
                                r.Status == "Pending"
                            ))
                        .ToListAsync();

                    foreach (var other in otherRequests)
                    {
                        other.Status = "Cancelled";

                        other.ResponseDeadline = null;
                    }

                    await db.SaveChangesAsync();

                    await transaction.CommitAsync();

                    // =================================================
                    // STEP 11: RESPONSE
                    // =================================================

                    return Ok(new
                    {
                        success = true,

                        message = "Course plan approved and all classes scheduled successfully.",

                        request_group_id = group.RequestGroupId,

                        plan_id = plan.PlanId,

                        plan_type = plan.PlanType,

                        plan_status = plan.Status,

                        approved_date = plan.ApprovedDate,

                        approved_by_tutor_id =
                            plan.ApprovedByTutorId,

                        original_duration_weeks =
                            plan.OriginalDurationWeeks,

                        original_classes_per_week =
                            plan.OriginalClassesPerWeek,

                        duration_weeks =
                            plan.RequestedDurationWeeks,

                        classes_per_week =
                            plan.RequestedClassesPerWeek,

                        total_classes = plan.TotalClasses,

                        start_date = plan.StartDate,

                        target_end_date = plan.TargetEndDate,

                        generated_classes = sessions.Select(s => new
                        {
                            date = s.Date,

                            day = s.Day,

                            time = s.Time
                        }).ToList()
                    });
                }

                // =====================================================
                // LEGACY REQUEST WITHOUT COURSE PLAN
                // =====================================================

                request.Status = "Accepted";

                request.ResponseDeadline = null;

                if (request.RequestGroupId.HasValue)
                {
                    group ??= await db.RequestGroups
                        .FirstOrDefaultAsync(g =>
                            g.RequestGroupId ==
                            request.RequestGroupId.Value);

                    if (group != null)
                    {
                        group.Status = "Accepted";

                        group.CurrentRequestId = request.RequestId;

                        var others = await db.Requests
                            .Where(r =>
                                r.RequestGroupId == group.RequestGroupId &&

                                r.RequestId != request.RequestId &&

                                (
                                    r.Status == "Queued" ||
                                    r.Status == "Pending"
                                ))
                            .ToListAsync();

                        foreach (var other in others)
                        {
                            other.Status = "Cancelled";

                            other.ResponseDeadline = null;
                        }
                    }
                }

                await db.SaveChangesAsync();

                await transaction.CommitAsync();

                return Ok(new
                {
                    success = true,

                    message = "Request accepted successfully."
                });
            }
            catch (Exception ex)
            {
                await transaction.RollbackAsync();

                return StatusCode(500, new
                {
                    success = false,

                    message = "Error while accepting request.",

                    error = ex.InnerException?.Message ?? ex.Message
                });
            }
        }


        //Tutor reject student classes request for nomal
        [Authorize]
        [HttpPut("reject-request/{id}")]
        public async Task<IActionResult> RejectRequest(int id)
        {
            var (request, error) = await GetOwnPendingRequest(id);

            if (error != null)
                return error;

            request!.Status = "Rejected";
            request.ResponseDeadline = null;

            // Pass the request on to the next queued tutor
            if (request.RequestGroupId.HasValue)
            {
                var group = await db.RequestGroups
                    .FirstOrDefaultAsync(g => g.RequestGroupId == request.RequestGroupId);

                if (group != null &&
                    group.Status == "Searching" &&
                    group.CurrentRequestId == request.RequestId)
                {
                    var next = await db.Requests
                        .Where(r =>
                            r.RequestGroupId == group.RequestGroupId &&
                            r.Status == "Queued")
                        .OrderBy(r => r.TutorSequence)
                        .FirstOrDefaultAsync();

                    if (next != null)
                    {
                        var now = DateTime.Now;

                        next.Status = "Pending";
                        next.RequestDate = now;
                        next.ResponseDeadline = now.AddMinutes(2);

                        group.CurrentRequestId = next.RequestId;
                    }
                    else
                    {
                        group.Status = "Rejected";
                        group.CurrentRequestId = null;
                    }
                }
            }

            await db.SaveChangesAsync();

            return Ok(new { message = "Request rejected" });
        }

        // Loads a request that belongs to the logged-in tutor and is still Pending
        private async Task<(Request? request, IActionResult? error)> GetOwnPendingRequest(int id)
        {
            var userIdClaim = User.FindFirst(ClaimTypes.NameIdentifier)?.Value;

            if (!int.TryParse(userIdClaim, out int userId))
                return (null, Unauthorized(new { message = "Invalid token" }));

            var tutor = await db.Tutors.FirstOrDefaultAsync(t => t.UserId == userId);

            if (tutor == null)
                return (null, NotFound(new { message = "Tutor not found" }));

            var request = await db.Requests.FindAsync(id);

            if (request == null)
                return (null, NotFound(new { message = "Request not found" }));

            if (request.TutorId != tutor.TutorId)
                return (null, StatusCode(403, new { message = "This request does not belong to you" }));

            if (request.Status != "Pending")
                return (null, BadRequest(new { message = $"This request is already {request.Status?.ToLower()}" }));

            return (request, null);
        }

        [Authorize]
        [HttpGet("all-courses")]
        public async Task<IActionResult> GetAllCourses()
        {
            try
            {
                var userIdClaim = User.FindFirst(ClaimTypes.NameIdentifier);

                if (userIdClaim == null ||
                    !int.TryParse(userIdClaim.Value, out int userId))
                {
                    return Unauthorized(new { message = "Invalid token." });
                }

                var tutor = await db.Tutors
                    .FirstOrDefaultAsync(t => t.UserId == userId);

                if (tutor == null)
                {
                    return NotFound(new { message = "Tutor not found." });
                }

                var tutorCourseStatuses = await db.TutorCourses
                    .Where(tc => tc.TutorId == tutor.TutorId)
                    .Select(tc => new
                    {
                        tc.CourseId,
                        tc.GradeVerificationStatus,

                        LatestEvidenceStatus = db.TutorCourseEvidences
                            .Where(e =>
                                e.TutorId == tc.TutorId &&
                                e.CourseId == tc.CourseId)
                            .OrderByDescending(e => e.UploadedDate)
                            .Select(e => e.VerificationStatus)
                            .FirstOrDefault()
                    })
                    .ToListAsync();

                var blockedCourseIds = tutorCourseStatuses
                    .Where(tc =>
                        !string.Equals(
                            tc.GradeVerificationStatus,
                            "Rejected",
                            StringComparison.OrdinalIgnoreCase)
                        &&
                        !string.Equals(
                            tc.LatestEvidenceStatus,
                            "Rejected",
                            StringComparison.OrdinalIgnoreCase))
                    .Select(tc => tc.CourseId)
                    .Distinct()
                    .ToList();

                var courses = await db.Courses
                    .Where(c => !blockedCourseIds.Contains(c.CourseId))
                    .OrderBy(c => c.CourseTitle)
                    .Select(c => new
                    {
                        course_id = c.CourseId,
                        course_name = c.CourseTitle,

                        // Admin-defined settings
                        is_programming = c.IsProgramming,
                        has_lab_component = c.HasLabComponent,

                        // Admin-defined rate limits
                        min_hourly_rate = c.AdminSetMinHourlyRate,
                        max_hourly_rate = c.AdminSetMaxHourlyRate
                    })
                    .ToListAsync();

                return Ok(new
                {
                    success = true,
                    message = "Available courses fetched successfully.",
                    total_courses = courses.Count,
                    courses
                });
            }
            catch (Exception ex)
            {
                return StatusCode(500, new
                {
                    message = "Error fetching available courses.",
                    error = ex.InnerException?.Message ?? ex.Message
                });
            }
        }

        [Authorize]
        [HttpGet("programming-languages")]
        public async Task<IActionResult> GetProgrammingLanguages()
        {
            try
            {
                var languages = await db.ProgrammingLanguages
                    .Where(l => l.Status == true)
                    .OrderBy(l => l.LanguageName)
                    .Select(l => new
                    {
                        language_id = l.LanguageId,
                        language_name = l.LanguageName
                    })
                    .ToListAsync();

                return Ok(new
                {
                    success = true,
                    message = "Programming languages fetched successfully.",
                    total_languages = languages.Count,
                    languages
                });
            }
            catch (Exception ex)
            {
                return StatusCode(500, new
                {
                    message = "Error fetching programming languages.",
                    error = ex.InnerException?.Message ?? ex.Message
                });
            }
        }

        [Authorize]
        [HttpGet("course-rate-range/{courseId}")]
        public async Task<IActionResult> GetCourseRateRange(int courseId)
        {
            try
            {
                if (courseId <= 0)
                {
                    return BadRequest(new
                    {
                        message = "Invalid course ID."
                    });
                }

                var course = await db.Courses
                    .Where(c => c.CourseId == courseId)
                    .Select(c => new
                    {
                        course_id = c.CourseId,
                        course_title = c.CourseTitle,

                        min_hourly_rate = c.AdminSetMinHourlyRate,
                        max_hourly_rate = c.AdminSetMaxHourlyRate,

                        is_programming = c.IsProgramming,
                        has_lab_component = c.HasLabComponent
                    })
                    .FirstOrDefaultAsync();

                if (course == null)
                {
                    return NotFound(new
                    {
                        message = "Course not found."
                    });
                }

                return Ok(new
                {
                    success = true,
                    message = "Course details fetched successfully.",

                    course_id = course.course_id,
                    course_title = course.course_title,

                    min_hourly_rate = course.min_hourly_rate,
                    max_hourly_rate = course.max_hourly_rate,

                    is_programming = course.is_programming,
                    has_lab_component = course.has_lab_component
                });
            }
            catch (Exception ex)
            {
                return StatusCode(500, new
                {
                    message = "Error fetching course rate range.",
                    error = ex.InnerException?.Message ?? ex.Message
                });
            }
        }

        [Authorize]
        [HttpPost("add-courses")]
        [Consumes("multipart/form-data")]
        public async Task<IActionResult> AddTutorCourses([FromForm] AddTutorCoursesDto dto)
        {
            var savedFilePaths = new List<string>();

            await using var transaction =
                await db.Database.BeginTransactionAsync();

            try
            {
                // =========================================
                // 1. VALIDATE REQUEST
                // =========================================

                if (dto?.Courses == null || dto.Courses.Count == 0)
                {
                    return BadRequest(new
                    {
                        success = false,
                        message = "No courses selected."
                    });
                }

                // =========================================
                // 2. GET LOGGED-IN TUTOR
                // =========================================

                var userIdClaim = User.FindFirst(ClaimTypes.NameIdentifier);

                if (userIdClaim == null ||
                    !int.TryParse(userIdClaim.Value, out int userId))
                {
                    return Unauthorized(new
                    {
                        message = "Invalid token or user ID."
                    });
                }

                var tutor = await db.Tutors
                    .FirstOrDefaultAsync(t => t.UserId == userId);

                if (tutor == null)
                {
                    return NotFound(new
                    {
                        message = "Tutor not found."
                    });
                }

                // =========================================
                // 3. BLOCKED TUTOR VALIDATION
                // =========================================

                if (string.Equals(
                    tutor.Status,
                    "Blocked",
                    StringComparison.OrdinalIgnoreCase))
                {
                    return StatusCode(403, new
                    {
                        success = false,
                        message = "Your account is blocked. You cannot add courses."
                    });
                }

                // =========================================
                // 4. INITIALIZE
                // =========================================

                var validGrades = new[]
                {
            "A", "B", "C", "D", "F"
        };

                var allowedExtensions = new[]
                {
            ".pdf", ".jpg", ".jpeg", ".png"
        };

                var processedCourseIds = new HashSet<int>();

                var coursesForEvidence =
                    new List<(TutorCourse TutorCourse, IFormFile File)>();

                int added = 0;
                int resubmitted = 0;
                int skipped = 0;

                // =========================================
                // 5. PROCESS EACH COURSE
                // =========================================

                foreach (var item in dto.Courses)
                {
                    // =====================================
                    // COURSE ID
                    // =====================================

                    if (item.CourseId <= 0)
                    {
                        return BadRequest(new
                        {
                            message = "Invalid course ID."
                        });
                    }

                    if (!processedCourseIds.Add(item.CourseId))
                    {
                        return BadRequest(new
                        {
                            message = $"Duplicate course ID: {item.CourseId}."
                        });
                    }

                    // =====================================
                    // GET ADMIN COURSE
                    // =====================================

                    var course = await db.Courses
                        .FirstOrDefaultAsync(c =>
                            c.CourseId == item.CourseId);

                    if (course == null)
                    {
                        return BadRequest(new
                        {
                            message = $"Course ID {item.CourseId} not found."
                        });
                    }

                    // =====================================
                    // TRANSCRIPT VALIDATION
                    // =====================================

                    if (item.TranscriptFile == null ||
                        item.TranscriptFile.Length == 0)
                    {
                        return BadRequest(new
                        {
                            message = $"Transcript is required for {course.CourseTitle}."
                        });
                    }

                    string extension = Path.GetExtension(
                        item.TranscriptFile.FileName
                    ).ToLowerInvariant();

                    if (!allowedExtensions.Contains(extension))
                    {
                        return BadRequest(new
                        {
                            message = "Only PDF, JPG, JPEG and PNG transcripts are allowed."
                        });
                    }

                    const long maxFileSize = 10 * 1024 * 1024;

                    if (item.TranscriptFile.Length > maxFileSize)
                    {
                        return BadRequest(new
                        {
                            message = "Transcript cannot exceed 10 MB."
                        });
                    }

                    // =====================================
                    // GRADE VALIDATION
                    // =====================================

                    string grade =
                        item.Grade?.Trim().ToUpperInvariant() ?? "";

                    if (!validGrades.Contains(grade))
                    {
                        return BadRequest(new
                        {
                            message = $"Invalid grade for {course.CourseTitle}."
                        });
                    }

                    // =====================================
                    // INSTITUTE VALIDATION
                    // =====================================

                    string institute = item.Institute?.Trim() ?? "";

                    if (string.IsNullOrWhiteSpace(institute) ||
                        institute.Length > 150)
                    {
                        return BadRequest(new
                        {
                            message = "Valid institute name is required. Maximum 150 characters."
                        });
                    }

                    // =====================================
                    // PREVIOUS TEACHER
                    // =====================================

                    string previousTeacher =
                        item.PreviousTeacher?.Trim() ?? "";

                    if (string.IsNullOrWhiteSpace(previousTeacher) ||
                        previousTeacher.Length > 150)
                    {
                        return BadRequest(new
                        {
                            message = "Valid previous teacher name is required. Maximum 150 characters."
                        });
                    }

                    // =====================================
                    // PREVIOUS TEACHER INSTITUTE
                    // =====================================

                    string previousTeacherInstitute =
                        item.PreviousTeacherInstitute?.Trim() ?? "";

                    if (string.IsNullOrWhiteSpace(previousTeacherInstitute) ||
                        previousTeacherInstitute.Length > 150)
                    {
                        return BadRequest(new
                        {
                            message = "Previous teacher institute is required. Maximum 150 characters."
                        });
                    }

                    // =====================================
                    // STUDY YEAR
                    // =====================================

                    if (item.StudyYear.HasValue &&
                        (item.StudyYear.Value < 1900 ||
                         item.StudyYear.Value > DateTime.Now.Year))
                    {
                        return BadRequest(new
                        {
                            message = "Invalid study year."
                        });
                    }

                    // =====================================
                    // HOURLY RATE VALIDATION
                    // =====================================

                    if (item.HourlyRate <= 0)
                    {
                        return BadRequest(new
                        {
                            message = $"Hourly rate must be greater than zero for {course.CourseTitle}."
                        });
                    }

                    if (!course.AdminSetMinHourlyRate.HasValue ||
                        !course.AdminSetMaxHourlyRate.HasValue)
                    {
                        return BadRequest(new
                        {
                            message = $"Hourly rate range is not configured for {course.CourseTitle}."
                        });
                    }

                    decimal minRate = course.AdminSetMinHourlyRate.Value;
                    decimal maxRate = course.AdminSetMaxHourlyRate.Value;

                    if (minRate <= 0 || maxRate <= 0 ||
                        minRate > maxRate)
                    {
                        return BadRequest(new
                        {
                            message = $"Invalid admin rate configuration for {course.CourseTitle}."
                        });
                    }

                    if (item.HourlyRate < minRate ||
                        item.HourlyRate > maxRate)
                    {
                        return BadRequest(new
                        {
                            message = $"Rate for {course.CourseTitle} must be between Rs. {minRate:0.##} and Rs. {maxRate:0.##}.",
                            course_id = course.CourseId,
                            course_name = course.CourseTitle,
                            min_rate = minRate,
                            max_rate = maxRate,
                            entered_rate = item.HourlyRate
                        });
                    }

                    // =====================================
                    // 6. PROGRAMMING SUBJECT VALIDATION
                    // =====================================

                    // Always use Admin's course settings.

                    bool isProgrammingSubject = course.IsProgramming;

                    bool hasLabComponent = course.HasLabComponent;

                    int? languageId = null;

                    bool? labCompleted = null;

                    // =====================================
                    // 7. PROGRAMMING LANGUAGE
                    // =====================================

                    if (isProgrammingSubject)
                    {
                        string languageName =
                            item.ProgrammingLanguage?.Trim() ?? "";

                        if (string.IsNullOrWhiteSpace(languageName))
                        {
                            return BadRequest(new
                            {
                                success = false,
                                message = $"Programming language is required for {course.CourseTitle}.",
                                course_id = course.CourseId,
                                is_programming = true
                            });
                        }

                        if (languageName.Length > 100)
                        {
                            return BadRequest(new
                            {
                                message = "Programming language cannot exceed 100 characters."
                            });
                        }

                        var language = await db.ProgrammingLanguages
                            .FirstOrDefaultAsync(l =>
                                l.LanguageName.ToLower() == languageName.ToLower()
                                && l.Status == true);

                        if (language == null)
                        {
                            return BadRequest(new
                            {
                                message = $"Programming language '{languageName}' does not exist or is inactive."
                            });
                        }

                        languageId = language.LanguageId;

                        // =================================
                        // 8. LAB COMPLETION / ABILITY
                        // =================================

                        if (hasLabComponent)
                        {
                            // IMPORTANT:
                            // null means tutor did not select Yes or No.
                            // true means tutor selected Yes.
                            // false means tutor selected No.

                            if (!item.LabCompleted.HasValue)
                            {
                                return BadRequest(new
                                {
                                    success = false,

                                    message = $"Please select whether you can complete the lab for {course.CourseTitle}.",

                                    course_id = course.CourseId,

                                    is_programming = true,

                                    has_lab_component = true,

                                    lab_answer_required = true
                                });
                            }

                            labCompleted = item.LabCompleted.Value;
                        }
                        else
                        {
                            // No lab question required.

                            labCompleted = null;
                        }
                    }
                    else
                    {
                        // Non-programming subject.

                        languageId = null;
                        labCompleted = null;
                    }

                    // =====================================
                    // 9. CHECK EXISTING TUTOR COURSE
                    // =====================================

                    var tutorCourse = await db.TutorCourses
                        .FirstOrDefaultAsync(tc =>
                            tc.TutorId == tutor.TutorId &&
                            tc.CourseId == item.CourseId);

                    string? latestEvidenceStatus = null;

                    if (tutorCourse != null)
                    {
                        latestEvidenceStatus =
                            await db.TutorCourseEvidences
                                .Where(e =>
                                    e.TutorId == tutor.TutorId &&
                                    e.CourseId == item.CourseId)
                                .OrderByDescending(e => e.UploadedDate)
                                .Select(e => e.VerificationStatus)
                                .FirstOrDefaultAsync();
                    }

                    bool courseRejected =
                        string.Equals(
                            tutorCourse?.GradeVerificationStatus,
                            "Rejected",
                            StringComparison.OrdinalIgnoreCase
                        );

                    bool transcriptRejected =
                        string.Equals(
                            latestEvidenceStatus,
                            "Rejected",
                            StringComparison.OrdinalIgnoreCase
                        );

                    bool canResubmit = courseRejected || transcriptRejected;

                    if (tutorCourse != null && !canResubmit)
                    {
                        skipped++;
                        continue;
                    }

                    // =====================================
                    // 10. ADD OR RESUBMIT COURSE
                    // =====================================

                    if (tutorCourse == null)
                    {
                        tutorCourse = new TutorCourse
                        {
                            TutorId = tutor.TutorId,
                            CourseId = item.CourseId,

                            Grade = grade,
                            Institute = institute,

                            // Save Yes / No answer.
                            LabCompleted = labCompleted,

                            GradeVerificationStatus = "Pending",

                            VerifiedBy = null,
                            VerifiedDate = null,
                            VerificationRemarks = null
                        };

                        db.TutorCourses.Add(tutorCourse);

                        added++;
                    }
                    else
                    {
                        // Update rejected course.

                        tutorCourse.Grade = grade;
                        tutorCourse.Institute = institute;

                        // Update Yes / No answer.
                        tutorCourse.LabCompleted = labCompleted;

                        tutorCourse.GradeVerificationStatus = "Pending";

                        tutorCourse.VerifiedBy = null;
                        tutorCourse.VerifiedDate = null;
                        tutorCourse.VerificationRemarks = null;

                        resubmitted++;
                    }

                    // =====================================
                    // 11. SAVE HOURLY RATE
                    // =====================================

                    var existingRate = await db.TutorCourseRates
                        .FirstOrDefaultAsync(r =>
                            r.TutorId == tutor.TutorId &&
                            r.CourseId == item.CourseId);

                    if (existingRate == null)
                    {
                        db.TutorCourseRates.Add(new TutorCourseRate
                        {
                            TutorId = tutor.TutorId,
                            CourseId = item.CourseId,

                            HourlyRate = item.HourlyRate,

                            AdminSetMinHourlyRate = minRate,
                            AdminSetMaxHourlyRate = maxRate
                        });
                    }
                    else
                    {
                        existingRate.HourlyRate = item.HourlyRate;

                        existingRate.AdminSetMinHourlyRate = minRate;
                        existingRate.AdminSetMaxHourlyRate = maxRate;
                    }

                    // =====================================
                    // 12. SAVE PREVIOUS TEACHER
                    // =====================================

                    var existingTeacher =
                        await db.TutorPreviousTeachers
                            .FirstOrDefaultAsync(p =>
                                p.TutorId == tutor.TutorId &&
                                p.CourseId == item.CourseId);

                    if (existingTeacher == null)
                    {
                        db.TutorPreviousTeachers.Add(
                            new TutorPreviousTeacher
                            {
                                TutorId = tutor.TutorId,
                                CourseId = item.CourseId,

                                TeacherName = previousTeacher,
                                Institute = previousTeacherInstitute,

                                StudyYear = item.StudyYear,
                                Description = null
                            });
                    }
                    else
                    {
                        existingTeacher.TeacherName = previousTeacher;

                        existingTeacher.Institute = previousTeacherInstitute;

                        existingTeacher.StudyYear = item.StudyYear;
                    }

                    // =====================================
                    // 13. UPDATE PROGRAMMING LANGUAGES
                    // =====================================

                    var oldLanguages =
                        await db.TutorCourseProgrammingLanguages
                            .Where(p =>
                                p.TutorId == tutor.TutorId &&
                                p.CourseId == item.CourseId)
                            .ToListAsync();

                    if (oldLanguages.Count > 0)
                    {
                        db.TutorCourseProgrammingLanguages
                            .RemoveRange(oldLanguages);
                    }

                    if (languageId.HasValue)
                    {
                        db.TutorCourseProgrammingLanguages.Add(
                            new TutorCourseProgrammingLanguage
                            {
                                TutorId = tutor.TutorId,
                                CourseId = item.CourseId,
                                LanguageId = languageId.Value
                            });
                    }

                    // =====================================
                    // 14. KEEP TRANSCRIPT FOR UPLOAD
                    // =====================================

                    coursesForEvidence.Add((
                        tutorCourse,
                        item.TranscriptFile
                    ));
                }

                // =========================================
                // 15. CHECK SUBMISSIONS
                // =========================================

                if (added == 0 && resubmitted == 0)
                {
                    return BadRequest(new
                    {
                        success = false,
                        message = "No new courses submitted. Courses may already be pending or verified.",
                        added,
                        resubmitted,
                        skipped
                    });
                }

                // =========================================
                // 16. SAVE COURSE INFORMATION
                // =========================================

                await db.SaveChangesAsync();

                // =========================================
                // 17. CREATE UPLOAD DIRECTORY
                // =========================================

                string uploadFolder = Path.Combine(
                    Directory.GetCurrentDirectory(),
                    "wwwroot",
                    "uploads",
                    "tutor-course-transcripts"
                );

                Directory.CreateDirectory(uploadFolder);

                // =========================================
                // 18. UPLOAD TRANSCRIPTS
                // =========================================

                foreach (var entry in coursesForEvidence)
                {
                    var tutorCourse = entry.TutorCourse;
                    var file = entry.File;

                    string extension =
                        Path.GetExtension(file.FileName).ToLowerInvariant();

                    string uniqueFileName =
                        $"Tutor_{tutor.TutorId}_Course_{tutorCourse.CourseId}_{Guid.NewGuid():N}{extension}";

                    string fullPath = Path.Combine(
                        uploadFolder,
                        uniqueFileName
                    );

                    await using (var stream = new FileStream(
                        fullPath,
                        FileMode.CreateNew,
                        FileAccess.Write))
                    {
                        await file.CopyToAsync(stream);
                    }

                    savedFilePaths.Add(fullPath);

                    string relativePath =
                        $"/uploads/tutor-course-transcripts/{uniqueFileName}";

                    // =================================
                    // CREATE EVIDENCE RECORD
                    // =================================

                    db.TutorCourseEvidences.Add(
                        new TutorCourseEvidence
                        {
                            TutorId = tutor.TutorId,
                            CourseId = tutorCourse.CourseId,

                            EvidenceType = "Transcript",

                            FileName = Path.GetFileName(file.FileName),
                            FilePath = relativePath,

                            UploadedDate = DateTime.UtcNow,

                            VerificationStatus = "Pending",

                            VerifiedBy = null,
                            VerifiedDate = null,
                            Remarks = null,

                            TutorCourse = tutorCourse
                        });
                }

                // =========================================
                // 19. SAVE EVIDENCE
                // =========================================

                await db.SaveChangesAsync();

                // =========================================
                // 20. COMMIT TRANSACTION
                // =========================================

                await transaction.CommitAsync();

                // =========================================
                // 21. SUCCESS RESPONSE
                // =========================================

                return Ok(new
                {
                    success = true,

                    message = "Tutor courses and transcripts submitted successfully.",

                    added,
                    resubmitted,
                    skipped,

                    verification_status = "Pending"
                });
            }
            catch (Exception ex)
            {
                await transaction.RollbackAsync();

                // Delete uploaded files if database operation fails.

                foreach (var filePath in savedFilePaths)
                {
                    try
                    {
                        if (System.IO.File.Exists(filePath))
                        {
                            System.IO.File.Delete(filePath);
                        }
                    }
                    catch
                    {
                        // Preserve original exception.
                    }
                }

                return StatusCode(500, new
                {
                    success = false,

                    message = "Error submitting tutor courses and transcripts.",

                    error = ex.InnerException?.Message ?? ex.Message
                });
            }
        }

        [Authorize]
        [HttpGet("my-courses")]
        public async Task<IActionResult> GetTutorCourses()
        {
            try
            {
                // =========================================
                // 1. GET LOGGED-IN USER
                // =========================================

                var userIdClaim = User.FindFirst(ClaimTypes.NameIdentifier);

                if (userIdClaim == null ||
                    !int.TryParse(userIdClaim.Value, out int userId))
                {
                    return Unauthorized(new
                    {
                        message = "Invalid token."
                    });
                }

                // =========================================
                // 2. FIND TUTOR
                // =========================================

                var tutor = await db.Tutors
                    .FirstOrDefaultAsync(t => t.UserId == userId);

                if (tutor == null)
                {
                    return NotFound(new
                    {
                        message = "Tutor not found."
                    });
                }

                // =========================================
                // 3. GET TUTOR COURSES
                // =========================================

                var courses = await (
                    from tc in db.TutorCourses

                    join c in db.Courses
                        on tc.CourseId equals c.CourseId

                    // LEFT JOIN RATE

                    join rate in db.TutorCourseRates
                        on new { tc.TutorId, tc.CourseId }
                        equals new { rate.TutorId, rate.CourseId }
                        into rates

                    from rate in rates.DefaultIfEmpty()

                    where tc.TutorId == tutor.TutorId

                    select new
                    {
                        // =================================
                        // COURSE INFORMATION
                        // =================================

                        course_id = c.CourseId,

                        course_name = c.CourseTitle,

                        is_programming_subject = c.IsProgramming,

                        has_lab_component = c.HasLabComponent,

                        // =================================
                        // TUTOR COURSE INFORMATION
                        // =================================

                        grade = tc.Grade,

                        institute = tc.Institute,

                        // =================================
                        // HOURLY RATE
                        // =================================

                        hourly_rate = rate != null
                            ? rate.HourlyRate
                            : 0,

                        admin_min_hourly_rate =
                            c.AdminSetMinHourlyRate,

                        admin_max_hourly_rate =
                            c.AdminSetMaxHourlyRate,

                        // =================================
                        // PREVIOUS TEACHER
                        // =================================

                        previous_teacher =
                            db.TutorPreviousTeachers
                                .Where(p =>
                                    p.TutorId == tc.TutorId &&
                                    p.CourseId == tc.CourseId)
                                .Select(p => p.TeacherName)
                                .FirstOrDefault(),

                        previous_teacher_institute =
                            db.TutorPreviousTeachers
                                .Where(p =>
                                    p.TutorId == tc.TutorId &&
                                    p.CourseId == tc.CourseId)
                                .Select(p => p.Institute)
                                .FirstOrDefault(),

                        study_year =
                            db.TutorPreviousTeachers
                                .Where(p =>
                                    p.TutorId == tc.TutorId &&
                                    p.CourseId == tc.CourseId)
                                .Select(p => p.StudyYear)
                                .FirstOrDefault(),

                        previous_teacher_description =
                            db.TutorPreviousTeachers
                                .Where(p =>
                                    p.TutorId == tc.TutorId &&
                                    p.CourseId == tc.CourseId)
                                .Select(p => p.Description)
                                .FirstOrDefault(),

                        // =================================
                        // PROGRAMMING LANGUAGE
                        // =================================

                        programming_language = (
                            from tcp in db.TutorCourseProgrammingLanguages

                            join pl in db.ProgrammingLanguages
                                on tcp.LanguageId equals pl.LanguageId

                            where tcp.TutorId == tc.TutorId
                                && tcp.CourseId == tc.CourseId

                            select pl.LanguageName

                        ).FirstOrDefault(),

                        // =================================
                        // LAB COMPLETION / ABILITY
                        // =================================

                        // Existing response field
                        lab_completed = tc.LabCompleted,

                        // Clearer response field
                        can_complete_lab = tc.LabCompleted,

                        // =================================
                        // GRADE VERIFICATION
                        // =================================

                        grade_verification_status =
                            tc.GradeVerificationStatus,

                        verified_by = tc.VerifiedBy,

                        verified_date = tc.VerifiedDate,

                        verification_remarks =
                            tc.VerificationRemarks,

                        // =================================
                        // TRANSCRIPT EVIDENCE
                        // =================================

                        transcript_evidence =
                            db.TutorCourseEvidences
                                .Where(e =>
                                    e.TutorId == tc.TutorId &&
                                    e.CourseId == tc.CourseId &&
                                    e.EvidenceType == "Transcript")
                                .OrderByDescending(e => e.UploadedDate)
                                .Select(e => new
                                {
                                    evidence_id = e.EvidenceId,

                                    file_name = e.FileName,

                                    file_path = e.FilePath,

                                    uploaded_date = e.UploadedDate,

                                    verification_status =
                                        e.VerificationStatus,

                                    verified_by = e.VerifiedBy,

                                    verified_date = e.VerifiedDate,

                                    remarks = e.Remarks
                                })
                                .FirstOrDefault()
                    }
                )
                .OrderBy(c => c.course_name)
                .ToListAsync();

                // =========================================
                // 4. RESPONSE
                // =========================================

                return Ok(new
                {
                    success = true,

                    message = "Tutor courses retrieved successfully.",

                    total_courses = courses.Count,

                    courses = courses
                });
            }
            catch (Exception ex)
            {
                return StatusCode(500, new
                {
                    success = false,

                    message = "Error retrieving tutor courses.",

                    error = ex.InnerException?.Message ?? ex.Message
                });
            }
        }

        [Authorize]
        [HttpGet("my-profile")]
        public async Task<IActionResult> GetTutorProfile()
        {
            try
            {
                var userIdClaim = User.FindFirst(ClaimTypes.NameIdentifier);

                if (userIdClaim == null)
                    return Unauthorized(new { message = "Invalid token" });

                int userId = int.Parse(userIdClaim.Value);

                var tutor = await db.Tutors
                    .Where(t => t.UserId == userId)
                    .Select(t => new
                    {
                        full_name = t.User.FullName,
                        email = t.User.Email,
                        cnic = t.User.Cnic,
                        phone = t.User.Phone,
                        experience = t.Experience,
                        qualification = t.Qualification,
                        radius = t.Radius
                    })
                    .FirstOrDefaultAsync();

                if (tutor == null)
                    return NotFound(new { message = "Tutor not found" });

                return Ok(tutor);
            }
            catch (Exception ex)
            {
                return StatusCode(500, new
                {
                    message = "Internal server error",
                    error = ex.Message
                });
            }
        }

        // STUDENT PROFILE API
        [Authorize]
        [HttpGet("student-profile/{studentId}")]
        public async Task<IActionResult> GetStudentProfile(int studentId)
        {
            try
            {
                // Debug Check
                Console.WriteLine($"Student ID Received: {studentId}");

                var studentData = await db.Students
                    .Include(s => s.User)
                    .Where(s => s.StudentId == studentId)
                    .Select(s => new
                    {
                        student_id = s.StudentId,

                        full_name = s.User.FullName,

                        email = s.User.Email,

                        cnic = s.User.Cnic,

                        phone = s.User.Phone,

                        //gender = s.User.Gender,

                        //address = s.User.Address,

                        //profile_image = s.User.ProfileImage,

                        location = s.Location,

                        latitude = s.Latitude,

                        longitude = s.Longitude,

                        //created_at = s.User.CreatedAt
                    })
                    .FirstOrDefaultAsync();

                if (studentData == null)
                {
                    return NotFound(new
                    {
                        message = "Student not found"
                    });
                }

                return Ok(studentData);
            }
            catch (Exception ex)
            {
                return BadRequest(new
                {
                    message = ex.Message
                });
            }
        }


        [Authorize]
        [HttpPut("edit-profile")]
        public async Task<IActionResult> EditTutorProfile([FromBody] EditTutorProfileDTO dto)
        {
            try
            {
                // =========================================
                // 1. GET LOGGED-IN USER ID FROM JWT
                // =========================================

                var userIdClaim = User.FindFirst(ClaimTypes.NameIdentifier);

                if (userIdClaim == null)
                {
                    return Unauthorized(new
                    {
                        message = "Invalid token"
                    });
                }

                int userId = int.Parse(userIdClaim.Value);

                // =========================================
                // 2. VALIDATE DTO
                // =========================================

                if (dto == null)
                {
                    return BadRequest(new
                    {
                        message = "Invalid request data"
                    });
                }

                if (string.IsNullOrWhiteSpace(dto.FullName))
                {
                    return BadRequest(new
                    {
                        message = "Full name is required"
                    });
                }

                if (string.IsNullOrWhiteSpace(dto.Phone))
                {
                    return BadRequest(new
                    {
                        message = "Phone number is required"
                    });
                }

                // =========================================
                // 3. FIND TUTOR
                // =========================================

                var tutor = await db.Tutors
                    .Include(t => t.User)
                    .FirstOrDefaultAsync(t => t.UserId == userId);

                if (tutor == null)
                {
                    return NotFound(new
                    {
                        message = "Tutor not found"
                    });
                }

                // =========================================
                // 4. CHECK CNIC DUPLICATE
                // =========================================

                if (!string.IsNullOrWhiteSpace(dto.Cnic))
                {
                    bool cnicExists = await db.Users.AnyAsync(u =>
                        u.Cnic == dto.Cnic && u.UserId != userId);

                    if (cnicExists)
                    {
                        return BadRequest(new
                        {
                            message = "This CNIC is already registered"
                        });
                    }
                }

                // =========================================
                // 5. UPDATE USER TABLE
                // =========================================

                tutor.User.FullName = dto.FullName.Trim();
                tutor.User.Phone = dto.Phone.Trim();

                if (!string.IsNullOrWhiteSpace(dto.Cnic))
                {
                    tutor.User.Cnic = dto.Cnic.Trim();
                }

                // =========================================
                // 6. UPDATE TUTOR TABLE
                // =========================================

                tutor.Experience = dto.Experience;
                tutor.Qualification = dto.Qualification;

                tutor.Radius = dto.Radius;

                // =========================================
                // 7. SAVE CHANGES
                // =========================================

                await db.SaveChangesAsync();

                // =========================================
                // 8. RETURN UPDATED PROFILE
                // =========================================

                return Ok(new
                {
                    message = "Tutor profile updated successfully",

                    full_name = tutor.User.FullName,
                    email = tutor.User.Email,
                    cnic = tutor.User.Cnic,
                    phone = tutor.User.Phone,
                    experience = tutor.Experience,
                    qualification = tutor.Qualification,
                    radius = tutor.Radius
                });
            }
            catch (Exception ex)
            {
                Console.WriteLine("EDIT TUTOR PROFILE ERROR: " + ex.Message);

                return StatusCode(500, new
                {
                    message = "Internal server error",
                    error = ex.Message
                });
            }
        }


        // TUTOR TODAY CLASSES API METHOD
        [Authorize]
        [HttpGet("today-classes")]
        public async Task<IActionResult> GetTodayClasses()
        {
            try
            {
                var userIdClaim = User.FindFirst(ClaimTypes.NameIdentifier);

                if (userIdClaim == null)
                {
                    return Unauthorized(new
                    {
                        success = false,
                        message = "Invalid token"
                    });
                }

                int userId = Convert.ToInt32(userIdClaim.Value);

                var tutor = await db.Tutors
                    .FirstOrDefaultAsync(t => t.UserId == userId);

                if (tutor == null)
                {
                    return NotFound(new
                    {
                        success = false,
                        message = "Tutor not found"
                    });
                }

                var today = DateOnly.FromDateTime(DateTime.Today);

                var classes = await (
                    from r in db.Requests

                    join s in db.Students
                        on r.StudentId equals s.StudentId

                    join su in db.Users
                        on s.UserId equals su.UserId

                    join c in db.Courses
                        on r.CourseId equals c.CourseId

                    where r.TutorId == tutor.TutorId
                          && r.Status == "Accepted"
                          && r.ClassDate == today

                    orderby r.Time

                    select new
                    {
                        request_id = r.RequestId,
                        student_id = s.StudentId,
                        student_name = su.FullName,
                        course_id = c.CourseId,
                        course_name = c.CourseTitle,
                        class_date = r.ClassDate,
                        day = r.Day,
                        time = r.Time,
                        request_type = r.RequestType,
                        status = r.Status,
                        request_date = r.RequestDate
                    }
                ).ToListAsync();

                return Ok(new
                {
                    success = true,
                    message = "Today's classes fetched successfully",
                    data = classes
                });
            }
            catch (Exception ex)
            {
                return StatusCode(500, new
                {
                    success = false,
                    message = ex.Message
                });
            }
        }

        // TUTOR ALL CLASSES API METHOD
        [Authorize]
        [HttpGet("all-classes")]
        public async Task<IActionResult> GetAllClasses()
        {
            try
            {
                // Get Logged In User ID
                var userIdClaim = User.FindFirst(ClaimTypes.NameIdentifier);

                if (userIdClaim == null)
                {
                    return Unauthorized(new
                    {
                        success = false,
                        message = "Invalid token"
                    });
                }

                int userId = Convert.ToInt32(userIdClaim.Value);

                // Find Tutor
                var tutor = await db.Tutors
                    .FirstOrDefaultAsync(t => t.UserId == userId);

                if (tutor == null)
                {
                    return NotFound(new
                    {
                        success = false,
                        message = "Tutor not found"
                    });
                }

                // Fetch All Classes
                var classes = await (
                    from r in db.Requests

                    join s in db.Students
                        on r.StudentId equals s.StudentId

                    join su in db.Users
                        on s.UserId equals su.UserId

                    join c in db.Courses
                        on r.CourseId equals c.CourseId

                    where r.TutorId == tutor.TutorId
                          && r.Status == "Accepted"

                    orderby r.ClassDate descending, r.Time

                    select new
                    {
                        request_id = r.RequestId,

                        student_id = s.StudentId,

                        student_name = su.FullName,

                        course_id = c.CourseId,
                        request_group_id = r.RequestGroupId,

                        course_name = c.CourseTitle,

                        class_date = r.ClassDate,

                        day = r.Day,

                        time = r.Time,

                        request_type = r.RequestType,

                        status = r.Status,

                        request_date = r.RequestDate
                    }
                ).ToListAsync();

                return Ok(new
                {
                    success = true,
                    message = "All classes fetched successfully",
                    data = classes
                });
            }
            catch (Exception ex)
            {
                return StatusCode(500, new
                {
                    success = false,
                    message = ex.Message
                });
            }
        }


        // ============================================================
        // 1. GET ALL AVAILABLE SLOTS FOR RE-SCHEDULE / PRE-SCHEDULE
        // ============================================================

        [HttpGet("available-slots/{requestId}/{requestType}")]
        public async Task<IActionResult> GetAvailableRescheduleSlots(int requestId, string requestType)
        {
            try
            {
                // STEP 1: GET ORIGINAL REQUEST

                var request = await db.Requests
                    .AsNoTracking()
                    .FirstOrDefaultAsync(x => x.RequestId == requestId);

                if (request == null)
                {
                    return NotFound(new
                    {
                        message = "Original class not found."
                    });
                }

                if (!request.ClassDate.HasValue)
                {
                    return BadRequest(new
                    {
                        message = "Original class date is missing."
                    });
                }

                // STEP 2: VALIDATE REQUEST TYPE

                if (string.IsNullOrWhiteSpace(requestType))
                {
                    return BadRequest(new
                    {
                        message = "Request type is required."
                    });
                }

                requestType = requestType.Trim();

                bool isReschedule = requestType.Equals(
                    "Reschedule",
                    StringComparison.OrdinalIgnoreCase);

                bool isPreschedule = requestType.Equals(
                    "Preschedule",
                    StringComparison.OrdinalIgnoreCase);

                if (!isReschedule && !isPreschedule)
                {
                    return BadRequest(new
                    {
                        message = "Request type must be Reschedule or Preschedule."
                    });
                }

                // STEP 3: GET ORIGINAL DATE AND DAY

                DateOnly originalDate = request.ClassDate.Value;

                DateOnly today = DateOnly.FromDateTime(DateTime.Today);

                string originalDay = NormalizeDay(
                    originalDate.DayOfWeek.ToString());

                // STEP 4-9: FIND AVAILABLE SLOTS
                // (logic extracted to FindRescheduleSlotsAsync)

                var availableSlots = await FindRescheduleSlotsAsync(
                    request,
                    isReschedule);

                // STEP 10: RETURN RESULT

                return Ok(new
                {
                    requestId = request.RequestId,
                    requestType = requestType,
                    originalClassDate = originalDate,
                    originalDay = originalDate.DayOfWeek.ToString(),
                    totalAvailableSlots = availableSlots.Count,
                    availableSlots
                });
            }
            catch (Exception ex)
            {
                return StatusCode(500, new
                {
                    message = "Error getting available slots.",
                    error = ex.Message
                });
            }
        }

        // ============================================================
        // HELPER: FIND AVAILABLE RESCHEDULE / PRESCHEDULE SLOTS
        // ============================================================

        private async Task<List<AvailableSlotDto>> FindRescheduleSlotsAsync(Request request, bool isReschedule)
        {
            DateOnly originalDate = request.ClassDate!.Value;

            DateOnly today = DateOnly.FromDateTime(DateTime.Today);

            string originalDay = NormalizeDay(
                originalDate.DayOfWeek.ToString());

            // TUTOR SCHEDULES
            var tutorSchedules = await db.Schedules
                .AsNoTracking()
                .Where(x => x.TutorId == request.TutorId)
                .ToListAsync();

            // STUDENT SCHEDULES
            var studentSchedules = await db.StudentSchedules
                .AsNoTracking()
                .Where(x => x.StudentId == request.StudentId)
                .ToListAsync();

            if (!tutorSchedules.Any() || !studentSchedules.Any())
                return new List<AvailableSlotDto>();

            // ACCEPTED CLASSES (exclude the original request itself)
            var bookedRequests = await db.Requests
                .AsNoTracking()
                .Where(x =>
                    x.Status == "Accepted" &&
                    x.RequestId != request.RequestId &&
                    (
                        x.TutorId == request.TutorId ||
                        x.StudentId == request.StudentId
                    ))
                .ToListAsync();

            // COMMON WEEKDAY + TIME SLOTS
            var matchingSlots = new List<(string Day, string Time)>();

            foreach (var tutorSlot in tutorSchedules)
            {
                if (NormalizeDay(tutorSlot.Day) != originalDay)
                    continue;

                if (!studentSchedules.Any(s =>
                        NormalizeDay(s.Day) == originalDay &&
                        NormalizeTime(s.Time) ==
                            NormalizeTime(tutorSlot.Time)))
                    continue;

                if (matchingSlots.Any(s =>
                        NormalizeTime(s.Time) ==
                        NormalizeTime(tutorSlot.Time)))
                    continue;

                matchingSlots.Add((
                    originalDay,
                    tutorSlot.Time
                ));
            }

            if (!matchingSlots.Any())
                return new List<AvailableSlotDto>();

            // GENERATE CANDIDATE DATES
            // Scan a wide window (120 days) instead of only a few
            // occurrences, so free dates beyond a fully-booked
            // weekly series are still found.

            var availableSlots = new List<AvailableSlotDto>();

            DateOnly scanStart;
            DateOnly scanEnd;

            if (isReschedule)
            {
                // Re-schedule: scan forward from the original date
                // (or today) up to 120 days ahead.

                DateOnly anchorDate =
                    originalDate > today ? originalDate : today;

                scanStart = anchorDate.AddDays(1);

                scanEnd = today.AddDays(120);
            }
            else
            {
                // Pre-schedule: scan backward from the day before the
                // original date, but never before today.

                scanStart = today;

                scanEnd = originalDate.AddDays(-1);
            }

            for (
                DateOnly currentDate = scanStart;
                currentDate <= scanEnd && availableSlots.Count < 8;
                currentDate = currentDate.AddDays(1))
            {
                // Only the original class weekday is allowed.
                if (
                    NormalizeDay(currentDate.DayOfWeek.ToString())
                    != originalDay)
                {
                    continue;
                }

                foreach (var slot in matchingSlots)
                {
                    if (availableSlots.Count >= 8)
                        break;

                    // CHECK TUTOR AVAILABILITY
                    if (!tutorSchedules.Any(t =>
                            NormalizeDay(t.Day) == slot.Day &&
                            NormalizeTime(t.Time) ==
                                NormalizeTime(slot.Time)))
                        continue;

                    // CHECK STUDENT AVAILABILITY
                    if (!studentSchedules.Any(s =>
                            NormalizeDay(s.Day) == slot.Day &&
                            NormalizeTime(s.Time) ==
                                NormalizeTime(slot.Time)))
                        continue;

                    // CHECK ACCEPTED CLASS CONFLICTS
                    if (bookedRequests.Any(x =>
                            x.ClassDate == currentDate &&
                            NormalizeTime(x.Time) ==
                                NormalizeTime(slot.Time)))
                        continue;

                    // PREVENT DUPLICATES
                    if (availableSlots.Any(x =>
                            DateOnly.FromDateTime(x.ClassDate) ==
                                currentDate &&
                            NormalizeTime(x.Time) ==
                                NormalizeTime(slot.Time)))
                        continue;

                    // ADD AVAILABLE SLOT
                    availableSlots.Add(new AvailableSlotDto
                    {
                        Day = currentDate.DayOfWeek.ToString(),
                        Time = slot.Time,
                        ClassDate =
                            currentDate.ToDateTime(TimeOnly.MinValue)
                    });
                }
            }

            return availableSlots
                .OrderBy(x => x.ClassDate)
                .ThenBy(x => x.Time)
                .ToList();
        }

        // ============================================================
        // AUTO RE-SCHEDULE (Tutor Today Classes)
        // ============================================================

        [HttpPost("reschedule")]
        public async Task<IActionResult> Reschedule([FromBody] RescheduleRequestIdDto dto)
        {
            try
            {
                // STEP 1: GET ORIGINAL REQUEST

                var request = await db.Requests
                    .FirstOrDefaultAsync(x =>
                        x.RequestId == dto.RequestId);

                if (request == null)
                    return NotFound(new
                    {
                        message = "Original class not found."
                    });

                if (!request.ClassDate.HasValue)
                    return BadRequest(new
                    {
                        message = "Original class date is missing."
                    });

                if (request.Status != "Accepted")
                    return BadRequest(new
                    {
                        message = "Only accepted (upcoming) classes can be rescheduled or pre-scheduled."
                    });

                // STEP 2: FIND A FREE SLOT

                var availableSlots = await FindRescheduleSlotsAsync(
                    request,
                    true);

                if (availableSlots.Count == 0)
                {
                    // NO FREE SLOT -> ask for manual scheduling
                    return Ok(new
                    {
                        success = true,
                        autoScheduled = false,
                        manualRequired = true,
                        message =
                            "No common free slot was found. Please select a day, time and date."
                    });
                }

                // STEP 3: AUTO-PICK THE EARLIEST FREE SLOT

                var slot = availableSlots.First();

                DateOnly originalDate = request.ClassDate.Value;

                DateOnly newDate =
                    DateOnly.FromDateTime(slot.ClassDate);

                // STEP 4: CREATE THE RE-SCHEDULE REQUEST

                var newRequest = new Request
                {
                    StudentId = request.StudentId,

                    TutorId = request.TutorId,

                    CourseId = request.CourseId,

                    Day = originalDate.DayOfWeek.ToString(),

                    Time = slot.Time,

                    ClassDate = newDate,

                    OriginalClassDate = originalDate,

                    Status = "RequestedByTutor",

                    RequestType = "Reschedule",

                    ParentRequestId = request.RequestId,

                    RequestDate = DateTime.Now,

                    LearningMode = request.LearningMode,

                    LearningDuration = request.LearningDuration,

                    LearningDurationUnit = request.LearningDurationUnit,

                    RequestGroupId = request.RequestGroupId,

                    TutorSequence = request.TutorSequence,

                    StudyGroupId = request.StudyGroupId
                };

                // SUPERSEDED ORIGINAL CLASS (no duplicate count)
                request.Status = "Rescheduled";

                db.Requests.Add(newRequest);

                await db.SaveChangesAsync();

                // STEP 5: RESPONSE

                return Ok(new
                {
                    success = true,

                    autoScheduled = true,

                    message = "Class rescheduled successfully.",

                    data = new
                    {
                        Day = slot.Day,

                        Time = slot.Time,

                        ClassDate =
                            newDate.ToDateTime(TimeOnly.MinValue)
                    }
                });
            }
            catch (Exception ex)
            {
                return StatusCode(500, new
                {
                    message = "Error rescheduling class.",
                    error = ex.Message
                });
            }
        }

        // ============================================================
        // MANUAL RE-SCHEDULE (Tutor Today Classes fallback)
        // ============================================================

        [HttpPost("manual-schedule")]
        public async Task<IActionResult> ManualSchedule([FromBody] ManualScheduleDto dto)
        {
            try
            {
                // STEP 1: GET ORIGINAL REQUEST

                var request = await db.Requests
                    .FirstOrDefaultAsync(x =>
                        x.RequestId == dto.RequestId);

                if (request == null)
                    return NotFound(new
                    {
                        message = "Original class not found."
                    });

                if (!request.ClassDate.HasValue)
                    return BadRequest(new
                    {
                        message = "Original class date is missing."
                    });

                if (request.Status != "Accepted")
                    return BadRequest(new
                    {
                        message = "Only accepted (upcoming) classes can be rescheduled or pre-scheduled."
                    });

                // STEP 2: VALIDATE INPUTS

                if (string.IsNullOrWhiteSpace(dto.Day) ||
                    string.IsNullOrWhiteSpace(dto.Time) ||
                    dto.ClassDate == null)
                {
                    return BadRequest(new
                    {
                        message = "Day, time and class date are required."
                    });
                }

                DateOnly originalDate = request.ClassDate.Value;

                DateOnly newDate =
                    DateOnly.FromDateTime(dto.ClassDate.Value);

                DateOnly today =
                    DateOnly.FromDateTime(DateTime.Today);

                string requestType =
                    (dto.RequestType ?? "Reschedule").Trim();

                bool isReschedule = requestType.Equals(
                    "Reschedule",
                    StringComparison.OrdinalIgnoreCase);

                if (isReschedule)
                {
                    if (newDate <= today || newDate <= originalDate)
                        return BadRequest(new
                        {
                            message =
                                "Rescheduled date must be after today and the original class date."
                        });
                }
                else
                {
                    if (newDate < today)
                        return BadRequest(new
                        {
                            message =
                                "You cannot select a date in the past."
                        });

                    if (newDate >= originalDate)
                        return BadRequest(new
                        {
                            message =
                                "Pre-scheduled date must be before the original class date."
                        });
                }

                string expectedDay =
                    NormalizeDay(originalDate.DayOfWeek.ToString());

                if (
                    NormalizeDay(newDate.DayOfWeek.ToString())
                    != expectedDay)
                {
                    return BadRequest(new
                    {
                        message =
                            "Selected date must have the same weekday as the original class."
                    });
                }

                if (NormalizeDay(dto.Day) != expectedDay)
                {
                    return BadRequest(new
                    {
                        message =
                            "Selected day does not match the original class weekday."
                    });
                }

                // STEP 3: CHECK AVAILABILITY

                var tutorSchedules = await db.Schedules
                    .AsNoTracking()
                    .Where(x => x.TutorId == request.TutorId)
                    .ToListAsync();

                var studentSchedules = await db.StudentSchedules
                    .AsNoTracking()
                    .Where(x => x.StudentId == request.StudentId)
                    .ToListAsync();

                bool tutorAvailable = tutorSchedules.Any(x =>
                    NormalizeDay(x.Day) == expectedDay &&
                    NormalizeTime(x.Time) == NormalizeTime(dto.Time)
                );

                bool studentAvailable = studentSchedules.Any(x =>
                    NormalizeDay(x.Day) == expectedDay &&
                    NormalizeTime(x.Time) == NormalizeTime(dto.Time)
                );

                if (!tutorAvailable || !studentAvailable)
                {
                    return BadRequest(new
                    {
                        message =
                            "Selected slot is not available for both tutor and student."
                    });
                }

                // STEP 4: CHECK ACCEPTED CLASS CONFLICT

                var bookedRequests = await db.Requests
                    .AsNoTracking()
                    .Where(x =>
                        x.Status == "Accepted" &&
                        x.RequestId != request.RequestId &&
                        x.ClassDate == newDate &&
                        (
                            x.TutorId == request.TutorId ||
                            x.StudentId == request.StudentId
                        ))
                    .ToListAsync();

                if (bookedRequests.Any(x =>
                        NormalizeTime(x.Time) ==
                        NormalizeTime(dto.Time)))
                {
                    return BadRequest(new
                    {
                        message = "Selected slot is already booked."
                    });
                }

                // STEP 5: CREATE THE REQUEST

                var newRequest = new Request
                {
                    StudentId = request.StudentId,

                    TutorId = request.TutorId,

                    CourseId = request.CourseId,

                    Day = originalDate.DayOfWeek.ToString(),

                    Time = dto.Time,

                    ClassDate = newDate,

                    OriginalClassDate = originalDate,

                    Status = "RequestedByTutor",

                    RequestType = isReschedule ?
                        "Reschedule" :
                        "Preschedule",

                    ParentRequestId = request.RequestId,

                    RequestDate = DateTime.Now,

                    LearningMode = request.LearningMode,

                    LearningDuration = request.LearningDuration,

                    LearningDurationUnit = request.LearningDurationUnit,

                    RequestGroupId = request.RequestGroupId,

                    TutorSequence = request.TutorSequence,

                    StudyGroupId = request.StudyGroupId
                };

                // SUPERSEDED ORIGINAL CLASS (no duplicate count)
                request.Status = "Rescheduled";

                db.Requests.Add(newRequest);

                await db.SaveChangesAsync();

                // STEP 6: RESPONSE

                return Ok(new
                {
                    success = true,
                    message =
                        "Schedule request sent to student successfully."
                });
            }
            catch (Exception ex)
            {
                return StatusCode(500, new
                {
                    message = "Error creating manual schedule request.",
                    error = ex.Message
                });
            }
        }

        // ============================================================
        // 2. CREATE RE-SCHEDULE REQUEST
        // ============================================================

        [HttpPost("create-reschedule")]
        public async Task<IActionResult> CreateReschedule([FromBody] RescheduleRequestDto dto)
        {
            try
            {
                // ==========================================
                // STEP 1: GET ORIGINAL REQUEST
                // ==========================================

                var oldRequest = await db.Requests
                    .FirstOrDefaultAsync(x =>
                        x.RequestId == dto.ParentRequestId);

                if (oldRequest == null)
                    return NotFound("Original class not found.");

                if (!oldRequest.ClassDate.HasValue)
                    return BadRequest("Original class date is missing.");

                // Only an accepted (upcoming) class can be rescheduled or
                // pre-scheduled. Rescheduling a class that is already
                // "Complete" (held) or already superseded would create a
                // duplicate class and inflate the total classes to hold.
                if (oldRequest.Status != "Accepted")
                {
                    return BadRequest(
                        "Only accepted (upcoming) classes can be rescheduled or pre-scheduled.");
                }

                if (string.IsNullOrWhiteSpace(dto.Time) ||
                    string.IsNullOrWhiteSpace(dto.Day))
                {
                    return BadRequest("Day and time are required.");
                }

                DateOnly originalDate = oldRequest.ClassDate.Value;

                DateOnly newDate =
                    DateOnly.FromDateTime(dto.NewClassDate);

                string expectedDay =
                    NormalizeDay(originalDate.DayOfWeek.ToString());

                string selectedDay = NormalizeDay(dto.Day);
                string selectedTime = NormalizeTime(dto.Time);

                // ==========================================
                // STEP 2: VALIDATE DATE
                // ==========================================

                DateOnly today =
                    DateOnly.FromDateTime(DateTime.Today);

                if (newDate <= today || newDate <= originalDate)
                {
                    return BadRequest(
                        "Rescheduled date must be after today and the original class date.");
                }

                if (NormalizeDay(newDate.DayOfWeek.ToString()) != expectedDay)
                {
                    return BadRequest(
                        "Selected date must have the same weekday as the original class.");
                }

                if (selectedDay != expectedDay)
                {
                    return BadRequest(
                        "Selected day does not match the original class weekday.");
                }

                // ==========================================
                // STEP 3: GET TUTOR SCHEDULES
                // Tutor_Schedule
                // ==========================================

                var tutorSchedules = await db.Schedules
                    .AsNoTracking()
                    .Where(x => x.TutorId == oldRequest.TutorId)
                    .ToListAsync();

                // ==========================================
                // STEP 4: GET STUDENT SCHEDULES
                // Student_Schedule
                // ==========================================

                var studentSchedules = await db.StudentSchedules
                    .AsNoTracking()
                    .Where(x => x.StudentId == oldRequest.StudentId)
                    .ToListAsync();

                // ==========================================
                // STEP 5: CHECK TUTOR AVAILABILITY
                // C# MEMORY COMPARISON
                // NO StartDate / EndDate
                // ==========================================

                bool tutorAvailable = tutorSchedules.Any(x =>
                    NormalizeDay(x.Day) == selectedDay &&
                    NormalizeTime(x.Time) == selectedTime
                );

                // ==========================================
                // STEP 6: CHECK STUDENT AVAILABILITY
                // C# MEMORY COMPARISON
                // NO StartDate / EndDate
                // ==========================================

                bool studentAvailable = studentSchedules.Any(x =>
                    NormalizeDay(x.Day) == selectedDay &&
                    NormalizeTime(x.Time) == selectedTime
                );

                if (!tutorAvailable || !studentAvailable)
                {
                    return BadRequest(
                        "Selected slot is not available for both tutor and student.");
                }

                // ==========================================
                // STEP 7: CHECK ACCEPTED CLASS CONFLICT
                // ==========================================

                var bookedRequests = await db.Requests
                    .AsNoTracking()
                    .Where(x =>
                        x.Status == "Accepted" &&
                        x.ClassDate == newDate &&
                        (
                            x.TutorId == oldRequest.TutorId ||
                            x.StudentId == oldRequest.StudentId
                        ))
                    .ToListAsync();

                bool slotBusy = bookedRequests.Any(x =>
                    NormalizeTime(x.Time) == selectedTime
                );

                if (slotBusy)
                {
                    return BadRequest(
                        "Selected slot is already booked.");
                }

                // ==========================================
                // STEP 8: CHECK PENDING REQUEST
                // ==========================================

                bool pendingExists = await db.Requests.AnyAsync(x =>
                    x.ParentRequestId == dto.ParentRequestId &&
                    x.RequestType == "Reschedule" &&
                    (
                        x.Status == "Pending" ||
                        x.Status == "RequestedByTutor"
                    ));

                if (pendingExists)
                {
                    return BadRequest(
                        "A reschedule request is already pending.");
                }

                // ==========================================
                // STEP 9: CREATE NEW REQUEST
                // ==========================================

                var newRequest = new Request
                {
                    StudentId = oldRequest.StudentId,

                    TutorId = oldRequest.TutorId,

                    CourseId = oldRequest.CourseId,

                    Day = originalDate.DayOfWeek.ToString(),

                    Time = dto.Time,

                    ClassDate = newDate,

                    OriginalClassDate = originalDate,

                    Status = "RequestedByTutor",

                    RequestType = "Reschedule",

                    ParentRequestId = oldRequest.RequestId,

                    RequestDate = DateTime.Now,

                    LearningMode = oldRequest.LearningMode,

                    LearningDuration = oldRequest.LearningDuration,

                    LearningDurationUnit = oldRequest.LearningDurationUnit,

                    RequestGroupId = oldRequest.RequestGroupId,

                    TutorSequence = oldRequest.TutorSequence,

                    StudyGroupId = oldRequest.StudyGroupId
                };

                // SUPERSEDED ORIGINAL CLASS:
                // The original class is replaced by this new request.
                // Mark it "Rescheduled" so it is no longer counted as a
                // class to hold (prevents 16 -> 17 duplicate class bug).
                oldRequest.Status = "Rescheduled";

                db.Requests.Add(newRequest);

                await db.SaveChangesAsync();

                // ==========================================
                // STEP 10: RESPONSE
                // ==========================================

                return Ok(new
                {
                    message = "Reschedule request sent successfully.",

                    requestId = newRequest.RequestId,

                    parentRequestId = oldRequest.RequestId,

                    parent_status = oldRequest.Status,

                    originalClassDate = originalDate,

                    newClassDate = newDate,

                    day = newRequest.Day,

                    time = newRequest.Time,

                    status = newRequest.Status
                });
            }
            catch (Exception ex)
            {
                return StatusCode(500, new
                {
                    message = "Error creating reschedule request.",
                    error = ex.Message
                });
            }
        }

        // ============================================================
        // 3. CREATE PRE-SCHEDULE REQUEST
        // ============================================================

        [HttpPost("create-preschedule")]
        public async Task<IActionResult> CreatePreschedule([FromBody] RescheduleRequestDto dto)
        {
            try
            {
                // ==========================================
                // STEP 1: GET ORIGINAL REQUEST
                // ==========================================

                var oldRequest = await db.Requests
                    .FirstOrDefaultAsync(x =>
                        x.RequestId == dto.ParentRequestId);

                if (oldRequest == null)
                    return NotFound("Original class not found.");

                if (!oldRequest.ClassDate.HasValue)
                    return BadRequest("Original class date is missing.");

                // Only an accepted (upcoming) class can be rescheduled or
                // pre-scheduled. Rescheduling a class that is already
                // "Complete" (held) or already superseded would create a
                // duplicate class and inflate the total classes to hold.
                if (oldRequest.Status != "Accepted")
                {
                    return BadRequest(
                        "Only accepted (upcoming) classes can be rescheduled or pre-scheduled.");
                }

                if (string.IsNullOrWhiteSpace(dto.Time) ||
                    string.IsNullOrWhiteSpace(dto.Day))
                {
                    return BadRequest("Day and time are required.");
                }

                DateOnly originalDate = oldRequest.ClassDate.Value;

                DateOnly newDate =
                    DateOnly.FromDateTime(dto.NewClassDate);

                string expectedDay =
                    NormalizeDay(originalDate.DayOfWeek.ToString());

                string selectedDay = NormalizeDay(dto.Day);
                string selectedTime = NormalizeTime(dto.Time);

                // ==========================================
                // STEP 2: VALIDATE PRESCHEDULE DATE
                // ==========================================

                DateOnly today =
                    DateOnly.FromDateTime(DateTime.Today);

                if (newDate < today)
                {
                    return BadRequest(
                        "You cannot select a date in the past.");
                }

                if (newDate >= originalDate)
                {
                    return BadRequest(
                        "Pre-scheduled date must be before the original class date.");
                }

                if (NormalizeDay(newDate.DayOfWeek.ToString()) != expectedDay)
                {
                    return BadRequest(
                        "Selected date must have the same weekday as the original class.");
                }

                if (selectedDay != expectedDay)
                {
                    return BadRequest(
                        "Selected day does not match the original class weekday.");
                }

                // ==========================================
                // STEP 3: GET TUTOR SCHEDULES
                // Tutor_Schedule
                // ==========================================

                var tutorSchedules = await db.Schedules
                    .AsNoTracking()
                    .Where(x => x.TutorId == oldRequest.TutorId)
                    .ToListAsync();

                // ==========================================
                // STEP 4: GET STUDENT SCHEDULES
                // Student_Schedule
                // ==========================================

                var studentSchedules = await db.StudentSchedules
                    .AsNoTracking()
                    .Where(x => x.StudentId == oldRequest.StudentId)
                    .ToListAsync();

                // ==========================================
                // STEP 5: CHECK TUTOR AVAILABILITY
                // C# MEMORY COMPARISON
                // NO StartDate / EndDate
                // ==========================================

                bool tutorAvailable = tutorSchedules.Any(x =>
                    NormalizeDay(x.Day) == selectedDay &&
                    NormalizeTime(x.Time) == selectedTime
                );

                // ==========================================
                // STEP 6: CHECK STUDENT AVAILABILITY
                // C# MEMORY COMPARISON
                // NO StartDate / EndDate
                // ==========================================

                bool studentAvailable = studentSchedules.Any(x =>
                    NormalizeDay(x.Day) == selectedDay &&
                    NormalizeTime(x.Time) == selectedTime
                );

                if (!tutorAvailable || !studentAvailable)
                {
                    return BadRequest(
                        "Selected slot is not available for both tutor and student.");
                }

                // ==========================================
                // STEP 7: CHECK ACCEPTED CLASS CONFLICT
                // ==========================================

                var bookedRequests = await db.Requests
                    .AsNoTracking()
                    .Where(x =>
                        x.Status == "Accepted" &&
                        x.ClassDate == newDate &&
                        (
                            x.TutorId == oldRequest.TutorId ||
                            x.StudentId == oldRequest.StudentId
                        ))
                    .ToListAsync();

                bool slotBusy = bookedRequests.Any(x =>
                    NormalizeTime(x.Time) == selectedTime
                );

                if (slotBusy)
                {
                    return BadRequest(
                        "Selected slot is already booked.");
                }

                // ==========================================
                // STEP 8: CHECK DUPLICATE PENDING REQUEST
                // ==========================================

                bool pendingExists = await db.Requests.AnyAsync(x =>
                    x.ParentRequestId == dto.ParentRequestId &&
                    x.RequestType == "Preschedule" &&
                    (
                        x.Status == "Pending" ||
                        x.Status == "RequestedByTutor"
                    ));

                if (pendingExists)
                {
                    return BadRequest(
                        "A preschedule request is already pending.");
                }

                // ==========================================
                // STEP 9: CREATE NEW REQUEST
                // ==========================================

                var newRequest = new Request
                {
                    StudentId = oldRequest.StudentId,

                    TutorId = oldRequest.TutorId,

                    CourseId = oldRequest.CourseId,

                    Day = originalDate.DayOfWeek.ToString(),

                    Time = dto.Time,

                    ClassDate = newDate,

                    OriginalClassDate = originalDate,

                    Status = "RequestedByTutor",

                    RequestType = "Preschedule",

                    ParentRequestId = oldRequest.RequestId,

                    RequestDate = DateTime.Now,

                    LearningMode = oldRequest.LearningMode,

                    LearningDuration = oldRequest.LearningDuration,

                    LearningDurationUnit = oldRequest.LearningDurationUnit,

                    RequestGroupId = oldRequest.RequestGroupId,

                    TutorSequence = oldRequest.TutorSequence,

                    StudyGroupId = oldRequest.StudyGroupId
                };

                // SUPERSEDED ORIGINAL CLASS:
                // The original class is replaced by this new request.
                // Mark it "Rescheduled" so it is no longer counted as a
                // class to hold (prevents 16 -> 17 duplicate class bug).
                oldRequest.Status = "Rescheduled";

                db.Requests.Add(newRequest);

                await db.SaveChangesAsync();

                // ==========================================
                // STEP 10: RESPONSE
                // ==========================================

                return Ok(new
                {
                    message = "Preschedule request sent successfully.",

                    requestId = newRequest.RequestId,

                    parentRequestId = oldRequest.RequestId,

                    parent_status = oldRequest.Status,

                    originalClassDate = originalDate,

                    newClassDate = newDate,

                    day = newRequest.Day,

                    time = newRequest.Time,

                    status = newRequest.Status
                });
            }
            catch (Exception ex)
            {
                return StatusCode(500, new
                {
                    message = "Error creating preschedule request.",
                    error = ex.Message
                });
            }
        }


        //Complete the class
        [Authorize]
        [HttpPut("complete-class/{requestId}")]
        public async Task<IActionResult> CompleteClass(int requestId)
        {
            try
            {
                // STEP 1: Get logged-in tutor
                var userIdClaim =
                    User.FindFirst(ClaimTypes.NameIdentifier)?.Value;

                if (!int.TryParse(userIdClaim, out int userId))
                {
                    return Unauthorized(new
                    {
                        success = false,
                        message = "Invalid user token."
                    });
                }

                var tutor = await db.Tutors
                    .FirstOrDefaultAsync(t => t.UserId == userId);

                if (tutor == null)
                {
                    return NotFound(new
                    {
                        success = false,
                        message = "Tutor not found."
                    });
                }

                // STEP 2: Find class
                var request = await db.Requests
                    .FirstOrDefaultAsync(r =>
                        r.RequestId == requestId);

                if (request == null)
                {
                    return NotFound(new
                    {
                        success = false,
                        message = "Request not found."
                    });
                }

                // STEP 3: Verify class belongs to logged-in tutor
                if (request.TutorId != tutor.TutorId)
                {
                    return Forbid();
                }

                if (request.Status != "Accepted" &&
                    request.Status != "Complete")
                {
                    return BadRequest(new
                    {
                        success = false,
                        message = "Only accepted classes can be marked completed."
                    });
                }

                // STEP 4: Mark this individual class completed
                request.Status = "Complete";

                RequestCoursePlan? plan = null;

                int completedClasses = 0;

                int totalClasses = 0;

                bool courseCompleted = false;

                // STEP 5: Find course plan
                if (request.RequestGroupId.HasValue)
                {
                    plan = await db.RequestCoursePlans
                        .FirstOrDefaultAsync(p =>
                            p.RequestGroupId ==
                            request.RequestGroupId.Value);
                }

                // STEP 6: Check all classes of this course
                if (plan != null)
                {
                    totalClasses = plan.TotalClasses;

                    var courseRequests = await db.Requests
                        .Where(r =>
                            r.RequestGroupId == request.RequestGroupId &&

                            r.StudentId == request.StudentId &&

                            r.TutorId == tutor.TutorId &&

                            r.CourseId == request.CourseId &&

                            r.Status != "Cancelled" &&

                            r.Status != "Rejected" &&

                            r.Status != "Rescheduled")
                        .ToListAsync();

                    completedClasses = courseRequests
                        .Count(r => r.Status == "Complete");

                    // STEP 7: Complete the entire course
                    if (courseRequests.Count >= plan.TotalClasses &&
                        completedClasses >= plan.TotalClasses)
                    {
                        plan.Status = "Completed";

                        plan.TargetEndDate =
                            request.ClassDate;

                        courseCompleted = true;
                    }
                }

                // STEP 8: Save changes
                await db.SaveChangesAsync();

                // STEP 9: Return response
                return Ok(new
                {
                    success = true,

                    message = courseCompleted
                        ? "Class completed. All required course classes are now completed."
                        : "Class marked as completed successfully.",

                    request_id = request.RequestId,

                    class_status = request.Status,

                    plan_id = plan?.PlanId,

                    plan_status = plan?.Status,

                    completed_classes = completedClasses,

                    total_classes = totalClasses,

                    remaining_classes = Math.Max(
                        0,
                        totalClasses - completedClasses
                    ),

                    course_completed = courseCompleted,

                    tutor_available = courseCompleted,

                    student_available = courseCompleted
                });
            }
            catch (Exception ex)
            {
                return StatusCode(500, new
                {
                    success = false,

                    message = "Error completing class.",

                    error = ex.InnerException?.Message ?? ex.Message
                });
            }
        }

        /// <summary>
        /// Ends the authenticated Tutor's active course relationship. Fee
        /// calculation, cancellation, slot release, and settlement insertion
        /// are atomic in CourseLeaveService.
        /// </summary>
        [Authorize(Roles = "Tutor")]
        [HttpPost("leave-course")]
        public async Task<IActionResult> LeaveCourse([FromBody] LeaveCourseRequest? request, CancellationToken cancellationToken)
        {
            if (request is null || request.RequestGroupId <= 0)
                return BadRequest(new { success = false, message = "request_group_id is required." });

            var userIdValue = User.FindFirst(ClaimTypes.NameIdentifier)?.Value;
            if (!int.TryParse(userIdValue, out var userId))
                return Unauthorized(new { success = false, message = "Invalid user token." });

            try
            {
                var result = await _courseLeaveService.LeaveAsync(
                    request.RequestGroupId,
                    userId,
                    "Tutor",
                    cancellationToken);

                return Ok(new
                {
                    success = result.Success,
                    already_processed = result.AlreadyProcessed,
                    message = result.Message,
                    request_group_id = result.RequestGroupId,
                    student_id = result.StudentId,
                    tutor_id = result.TutorId,
                    course_id = result.CourseId,
                    completed_classes = result.CompletedClasses,
                    completed_hours = result.CompletedHours,
                    hourly_rate = result.HourlyRate,
                    payable_amount = result.PayableAmount,
                    cancelled_future_classes = result.CancelledFutureClasses
                });
            }
            catch (CourseLeaveException ex)
            {
                return StatusCode(ex.StatusCode, new { success = false, message = ex.Message });
            }
            catch (Exception)
            {
                return StatusCode(500, new
                {
                    success = false,
                    message = "Unable to leave the course. No changes were committed."
                });
            }
        }

        // CANCEL the CLASS
        [Authorize]
        [HttpPut("cancel-class/{requestId}")]
        public async Task<IActionResult> CancelClass(int requestId)
        {
            try
            {
                var request = await db.Requests
                    .FirstOrDefaultAsync(x =>
                        x.RequestId == requestId);

                if (request == null)
                {
                    return NotFound(new
                    {
                        success = false,
                        message = "Request not found"
                    });
                }

                request.Status = "Cancelled";

                await db.SaveChangesAsync();

                return Ok(new
                {
                    success = true,
                    message = "Class cancelled successfully"
                });
            }
            catch (Exception ex)
            {
                return StatusCode(500, new
                {
                    success = false,
                    message = ex.Message
                });
            }
        }

        [Authorize]
        [HttpGet("cancel-classes")]
        public async Task<IActionResult> GetAllCancelClasses()
        {
            try
            {
                // Get Logged In User ID
                var userIdClaim = User.FindFirst(ClaimTypes.NameIdentifier);

                if (userIdClaim == null)
                {
                    return Unauthorized(new
                    {
                        success = false,
                        message = "Invalid token"
                    });
                }

                int userId = Convert.ToInt32(userIdClaim.Value);

                // Find Tutor
                var tutor = await db.Tutors
                    .FirstOrDefaultAsync(t => t.UserId == userId);

                if (tutor == null)
                {
                    return NotFound(new
                    {
                        success = false,
                        message = "Tutor not found"
                    });
                }

                // Fetch All Classes
                var classes = await (
                    from r in db.Requests

                    join s in db.Students
                        on r.StudentId equals s.StudentId

                    join su in db.Users
                        on s.UserId equals su.UserId

                    join c in db.Courses
                        on r.CourseId equals c.CourseId

                    where r.TutorId == tutor.TutorId
                          && r.Status == "Cancelled"

                    orderby r.ClassDate descending, r.Time

                    select new
                    {
                        request_id = r.RequestId,

                        student_id = s.StudentId,

                        student_name = su.FullName,

                        course_id = c.CourseId,

                        course_name = c.CourseTitle,

                        class_date = r.ClassDate,

                        day = r.Day,

                        time = r.Time,

                        request_type = r.RequestType,

                        status = r.Status,

                        request_date = r.RequestDate
                    }
                ).ToListAsync();

                return Ok(new
                {
                    success = true,
                    message = "All classes fetched successfully",
                    data = classes
                });
            }
            catch (Exception ex)
            {
                return StatusCode(500, new
                {
                    success = false,
                    message = ex.Message
                });
            }
        }

        [Authorize]
        [HttpGet("tutor-class-history")]
        public async Task<IActionResult> GetTutorClassHistory()
        {
            try
            {
                // Get Logged-in User ID from Token
                var userIdClaim = User.FindFirst(ClaimTypes.NameIdentifier);

                if (userIdClaim == null)
                {
                    return Unauthorized(new
                    {
                        success = false,
                        message = "Invalid token"
                    });
                }

                int userId = Convert.ToInt32(userIdClaim.Value);

                // Find Tutor using UserId
                var tutor = await db.Tutors
                    .FirstOrDefaultAsync(t => t.UserId == userId);

                if (tutor == null)
                {
                    return NotFound(new
                    {
                        success = false,
                        message = "Tutor not found"
                    });
                }

                int tutorId = tutor.TutorId;

                // Fetch History
                var history = await (
                    from r in db.Requests

                    join s in db.Students
                        on r.StudentId equals s.StudentId

                    join u in db.Users
                        on s.UserId equals u.UserId

                    join c in db.Courses
                        on r.CourseId equals c.CourseId

                    where r.TutorId == tutorId
                          && r.Status == "Complete"

                    orderby r.ClassDate descending

                    select new
                    {
                        request_id = r.RequestId,

                        student_id = s.StudentId,
                        student_name = u.FullName,

                        tutor_id = r.TutorId,

                        course_id = c.CourseId,
                        course_name = c.CourseTitle,

                        status = r.Status,
                        request_type = r.RequestType,

                        class_date = r.ClassDate,
                        day = r.Day,
                        time = r.Time,

                        request_date = r.RequestDate
                    }

                ).ToListAsync();

                return Ok(new
                {
                    success = true,
                    message = "Tutor class history fetched successfully",
                    data = history
                });
            }
            catch (Exception ex)
            {
                return StatusCode(500, new
                {
                    success = false,
                    message = ex.Message
                });
            }
        }

        [HttpGet("my-dashboard")]
        [Authorize]
        public async Task<IActionResult> GetTutorDashboard()
        {
            var userIdClaim = User.FindFirst(ClaimTypes.NameIdentifier)?.Value;

            if (string.IsNullOrEmpty(userIdClaim))
                return Unauthorized();

            int userId = int.Parse(userIdClaim);

            var tutor = await db.Tutors
                .FirstOrDefaultAsync(t => t.UserId == userId);

            if (tutor == null)
                return NotFound(new { message = "Tutor not found" });

            var requests = await db.Requests
                .Include(r => r.Student)
                .ThenInclude(s => s.User)
                .Where(r =>
                    r.TutorId == tutor.TutorId &&
                    (r.Status == "Accepted" || r.Status == "Complete"))
                .ToListAsync();

            var result = new TutorDashboardDto
            {
                TotalClasses = requests.Count,

                Students = requests
                    .Where(r => r.Student != null)
                    .GroupBy(r => new
                    {
                        StudentId = r.Student!.StudentId,
                        StudentName = r.Student.User != null
                            ? r.Student.User.FullName
                            : "Unknown Student"
                    })
                    .Select(g => new TutorStudentClassDto
                    {
                        StudentId = g.Key.StudentId,
                        StudentName = g.Key.StudentName ?? "Unknown Student",
                        TotalClasses = g.Count(),

                        Classes = g.Select(c => new ClassDetailDto
                        {
                            RequestId = c.RequestId,
                            ClassDate = c.ClassDate,
                            Time = c.Time,
                            RequestType = c.RequestType,
                            Status = c.Status
                        }).ToList()
                    })
                    .OrderBy(x => x.StudentName)
                    .ToList()
            };

            return Ok(result);
        }

        [Authorize]
        [HttpPost("mark-course-done")]
        public async Task<IActionResult> MarkCourseDone([FromBody] MarkCourseDoneRequest request)
        {
            try
            {
                // STEP 1: Logged-in tutor
                var userIdClaim =
                    User.FindFirst(ClaimTypes.NameIdentifier);

                if (userIdClaim == null ||
                    !int.TryParse(userIdClaim.Value, out int userId))
                {
                    return Unauthorized(new
                    {
                        message = "Invalid token."
                    });
                }

                var tutor = await db.Tutors
                    .FirstOrDefaultAsync(t => t.UserId == userId);

                if (tutor == null)
                {
                    return NotFound(new
                    {
                        message = "Tutor not found."
                    });
                }

                // STEP 2: Verify student
                var student = await db.Students
                    .FirstOrDefaultAsync(s =>
                        s.StudentId == request.StudentId);

                if (student == null)
                {
                    return BadRequest(new
                    {
                        message = "Student not found."
                    });
                }

                // STEP 3: Verify tutor course
                var tutorCourse = await db.TutorCourses
                    .FirstOrDefaultAsync(tc =>
                        tc.TutorId == tutor.TutorId &&
                        tc.CourseId == request.CourseId);

                if (tutorCourse == null)
                {
                    return BadRequest(new
                    {
                        message = "Course not assigned to tutor."
                    });
                }

                // STEP 4: Get the approved course plan (if any)
                var plan = await db.RequestCoursePlans
                    .Include(p => p.RequestGroup)
                    .Where(p =>
                        p.RequestGroup.StudentId == request.StudentId &&
                        p.RequestGroup.CourseId == request.CourseId &&
                        p.ApprovedByTutorId == tutor.TutorId)
                    .OrderByDescending(p => p.CreatedDate)
                    .FirstOrDefaultAsync();

                // NOTE:
                // The plan status is NOT used to block this action anymore.
                // A plan stays "Approved" while its classes are being
                // completed one by one, so checking
                // (plan.Status != "Completed") always blocked the tutor.
                // The real check is done below on the actual class rows.

                // STEP 5: Get actual classes
                var classesQuery = db.Requests.Where(r =>
                    r.StudentId == request.StudentId &&
                    r.TutorId == tutor.TutorId &&
                    r.CourseId == request.CourseId);

                if (plan != null)
                {
                    classesQuery = classesQuery.Where(r =>
                        r.RequestGroupId == plan.RequestGroupId);
                }

                var classes = await classesQuery.ToListAsync();

                if (!classes.Any())
                {
                    return BadRequest(new
                    {
                        message = "No classes found."
                    });
                }

                // A class row is superseded when another reschedule /
                // preschedule request replaced it (ParentRequestId points
                // to it). Superseded rows must not be counted again.
                var supersededIds = classes
                    .Where(c => c.ParentRequestId != null)
                    .Select(c => c.ParentRequestId.Value)
                    .ToHashSet();

                // Only "live" class rows must be completed. Cancelled /
                // Rejected / Expired / Rescheduled rows are not part of
                // the active series.
                var liveClasses = classes
                    .Where(c =>
                        c.Status != "Cancelled" &&
                        c.Status != "Rejected" &&
                        c.Status != "Expired" &&
                        c.Status != "Rescheduled" &&
                        !supersededIds.Contains(c.RequestId))
                    .ToList();

                if (!liveClasses.Any())
                {
                    return BadRequest(new
                    {
                        message = "No active classes found for this course."
                    });
                }

                int completedCount = liveClasses.Count(c =>
                    c.Status == "Complete");

                int requiredCount = liveClasses.Count;

                // Never automatically complete remaining classes.
                if (completedCount < requiredCount)
                {
                    return BadRequest(new
                    {
                        message = "All required classes must be completed before finalizing the course.",

                        completed_classes = completedCount,

                        required_classes = requiredCount,

                        remaining_classes = requiredCount - completedCount
                    });
                }

                // STEP 6: Get hourly rate
                var rate = await db.TutorCourseRates
                    .FirstOrDefaultAsync(r =>
                        r.TutorId == tutor.TutorId &&
                        r.CourseId == request.CourseId);

                if (rate == null)
                {
                    return BadRequest(new
                    {
                        message = "Hourly rate not found."
                    });
                }

                // STEP 7: Calculate total hours
                // Only classes that were actually held (Complete + live).
                decimal totalHours = 0;

                foreach (var cls in liveClasses.Where(c =>
                    c.Status == "Complete"))
                {
                    if (string.IsNullOrWhiteSpace(cls.Time))
                        continue;

                    var parts = cls.Time.Split('-');

                    if (parts.Length != 2)
                        continue;

                    string startText = parts[0].Trim();
                    string endText = parts[1].Trim();

                    // Detect AM/PM from ending time
                    bool endHasPM = endText.EndsWith(
                        "pm", StringComparison.OrdinalIgnoreCase);

                    bool endHasAM = endText.EndsWith(
                        "am", StringComparison.OrdinalIgnoreCase);

                    bool startHasAMPM =
                        startText.EndsWith("am", StringComparison.OrdinalIgnoreCase) ||
                        startText.EndsWith("pm", StringComparison.OrdinalIgnoreCase);

                    // If starting time has no AM/PM, inherit it from ending time.
                    if (!startHasAMPM)
                    {
                        if (endHasPM)
                            startText += " PM";
                        else if (endHasAM)
                            startText += " AM";
                    }

                    if (TimeOnly.TryParse(startText, out TimeOnly start) &&
                        TimeOnly.TryParse(endText, out TimeOnly end))
                    {
                        decimal classHours =
                            (decimal)(end - start).TotalHours;

                        // Handle ranges such as 11:00-1:00 pm.
                        if (classHours <= 0 && !startHasAMPM && endHasPM)
                        {
                            string alternativeStart =
                                parts[0].Trim() + " AM";

                            if (TimeOnly.TryParse(
                                alternativeStart, out TimeOnly morningStart))
                            {
                                classHours =
                                    (decimal)(end - morningStart).TotalHours;
                            }
                        }

                        // Handle overnight classes.
                        if (classHours < 0)
                            classHours += 24;

                        totalHours += classHours;
                    }
                }

                decimal totalFee = totalHours * rate.HourlyRate;

                // STEP 8: Save tutor course completion
                tutorCourse.IsCompleted = true;

                tutorCourse.CompletedDate = DateTime.Now;

                if (!string.IsNullOrWhiteSpace(request.Grade))
                {
                    tutorCourse.Grade =
                        request.Grade.Trim().ToUpper();
                }

                // Mark the plan as completed too, so the plan status
                // matches the real state of the course.
                if (plan != null && plan.Status != "Completed")
                {
                    plan.Status = "Completed";
                }

                // STEP 9: Create or update student course fee
                var fee = await db.StudentCourseFees
                    .FirstOrDefaultAsync(f =>
                        f.StudentId == request.StudentId &&
                        f.TutorId == tutor.TutorId &&
                        f.CourseId == request.CourseId);

                if (fee == null)
                {
                    db.StudentCourseFees.Add(new StudentCourseFee
                    {
                        StudentId = request.StudentId,

                        TutorId = tutor.TutorId,

                        CourseId = request.CourseId,

                        TotalFee = totalFee,

                        CreatedDate = DateTime.Now
                    });
                }
                else
                {
                    fee.TotalFee = totalFee;

                    fee.CreatedDate = DateTime.Now;
                }

                await db.SaveChangesAsync();

                return Ok(new
                {
                    success = true,

                    message = "Course finalized successfully.",

                    student_id = request.StudentId,

                    tutor_id = tutor.TutorId,

                    course_id = request.CourseId,

                    completed_classes = completedCount,

                    total_classes = requiredCount,

                    totalHours = totalHours,

                    hourlyRate = rate.HourlyRate,

                    totalFee = totalFee,

                    course_status = "Completed"
                });
            }
            catch (Exception ex)
            {
                return StatusCode(500, new
                {
                    message = "Error finalizing course.",

                    error = ex.InnerException?.Message ?? ex.Message
                });
            }
        }

        [Authorize]
        [HttpGet("my-courses-for-mark-as-done")]
        public async Task<IActionResult> GetTutorCoursesForMarkDone()
        {
            try
            {
                var userIdClaim = User.FindFirst(ClaimTypes.NameIdentifier);

                if (userIdClaim == null)
                    return Unauthorized(new { message = "Invalid token" });

                int userId = int.Parse(userIdClaim.Value);

                var tutor = await db.Tutors
                    .FirstOrDefaultAsync(t => t.UserId == userId);

                if (tutor == null)
                    return NotFound(new { message = "Tutor not found" });

                var data = await db.Requests
                    .Where(r => r.TutorId == tutor.TutorId)
                    .GroupBy(r => new
                    {
                        r.StudentId,
                        r.CourseId,
                        r.TutorId
                    })
                    .Select(g => new
                    {
                        request_id = g.First().RequestId,

                        student_id = g.Key.StudentId,
                        student_name = g.First().Student.User.FullName,

                        course_id = g.Key.CourseId,
                        course_name = g.First().Course.CourseTitle,

                        status = g.First().Status,

                        is_completed = db.TutorCourses
                            .Where(tc => tc.TutorId == tutor.TutorId &&
                                         tc.CourseId == g.Key.CourseId)
                            .Select(tc => tc.IsCompleted)
                            .FirstOrDefault(),

                        completed_date = db.TutorCourses
                            .Where(tc => tc.TutorId == tutor.TutorId &&
                                         tc.CourseId == g.Key.CourseId)
                            .Select(tc => tc.CompletedDate)
                            .FirstOrDefault(),

                        grade = db.TutorCourses
                            .Where(tc => tc.TutorId == tutor.TutorId &&
                                         tc.CourseId == g.Key.CourseId)
                            .Select(tc => tc.Grade)
                            .FirstOrDefault()
                    })
                    .OrderBy(x => x.student_name)
                    .ThenBy(x => x.course_name)
                    .ToListAsync();

                return Ok(data);
            }
            catch (Exception ex)
            {
                return StatusCode(500, new
                {
                    message = ex.InnerException?.Message ?? ex.Message
                });
            }
        }

        [Authorize]
        [HttpGet("my-students")]
        public async Task<IActionResult> GetMyStudents()
        {
            var userIdClaim = User.FindFirst(ClaimTypes.NameIdentifier);

            if (userIdClaim == null)
                return Unauthorized(new { message = "Invalid token" });

            int userId = int.Parse(userIdClaim.Value);

            var tutor = await db.Tutors
                .FirstOrDefaultAsync(t => t.UserId == userId);

            if (tutor == null)
                return NotFound(new { message = "Tutor not found" });

            var students = await db.Requests
                .Where(r =>
                    r.TutorId == tutor.TutorId &&
                    (r.Status == "Accepted" || r.Status == "Complete" || r.Status == "Cancelled"))
                .Select(r => new TutorStudentCourseDto
                {
                    StudentId = r.Student.StudentId,
                    StudentName = r.Student.User.FullName,

                    CourseId = r.CourseId.Value,
                    CourseName = r.Course.CourseTitle,

                    IsCompleted =
                        db.TutorCourses
                        .Where(tc =>
                            tc.TutorId == tutor.TutorId &&
                            tc.CourseId == r.CourseId)
                        .Select(tc => tc.IsCompleted)
                        .FirstOrDefault(),

                    CompletedDate =
                        db.TutorCourses
                        .Where(tc =>
                            tc.TutorId == tutor.TutorId &&
                            tc.CourseId == r.CourseId)
                        .Select(tc => tc.CompletedDate)
                        .FirstOrDefault(),

                    FeedbackGiven =
                        db.Feedbacks.Any(f =>
                            f.StudentId == r.StudentId &&
                            f.TutorId == tutor.TutorId &&
                            f.CourseId == r.CourseId)
                })
                .Distinct()
                .ToListAsync();

            return Ok(students);
        }

        [Authorize]
        [HttpPost("complete-course")]
        public async Task<IActionResult> CompleteCourse([FromBody] CompleteCourseRequest request)
        {
            var userIdClaim = User.FindFirst(ClaimTypes.NameIdentifier);

            if (userIdClaim == null)
                return Unauthorized(new { message = "Invalid token" });

            int userId = int.Parse(userIdClaim.Value);

            var tutor = await db.Tutors
                .FirstOrDefaultAsync(t => t.UserId == userId);

            if (tutor == null)
                return NotFound();

            var tutorCourse = await db.TutorCourses
                .FirstOrDefaultAsync(tc =>
                    tc.TutorId == tutor.TutorId &&
                    tc.CourseId == request.CourseId);

            if (tutorCourse == null)
                return NotFound();

            tutorCourse.IsCompleted = true;
            tutorCourse.CompletedDate = DateTime.UtcNow;

            await db.SaveChangesAsync();

            return Ok(new
            {
                message = "Course completed successfully"
            });
        }

        [Authorize]
        [HttpPost("give-feedback")]
        public async Task<IActionResult> GiveFeedback([FromBody] TutorFeedbackRequest request)
        {
            var userIdClaim = User.FindFirst(ClaimTypes.NameIdentifier);

            if (userIdClaim == null)
                return Unauthorized(new { message = "Invalid token" });

            int userId = int.Parse(userIdClaim.Value);

            var tutor = await db.Tutors
                .FirstOrDefaultAsync(t => t.UserId == userId);

            if (tutor == null)
                return NotFound();

            bool exists = await db.Feedbacks.AnyAsync(f =>
                f.StudentId == request.StudentId &&
                f.CourseId == request.CourseId &&
                f.TutorId == tutor.TutorId);

            if (exists)
            {
                return BadRequest(new
                {
                    message = "Feedback already submitted"
                });
            }

            Feedback feedback = new Feedback
            {
                StudentId = request.StudentId,
                TutorId = tutor.TutorId,
                CourseId = request.CourseId,
                Rating = request.Rating,
                Comment = request.Comment,
                FeedbackBy = "Tutor",
                FeedbackDate = DateTime.UtcNow
            };

            db.Feedbacks.Add(feedback);

            await db.SaveChangesAsync();

            return Ok(new
            {
                message = "Feedback submitted successfully"
            });
        }


        // To get Pre-Schedule and Re-Schedule notifications
        [HttpGet("notifications")]
        [Authorize]
        public async Task<IActionResult> GetNotifications()
        {
            try
            {
                var userIdClaim = User.FindFirst(ClaimTypes.NameIdentifier);

                if (userIdClaim == null)
                {
                    return Unauthorized(new
                    {
                        success = false,
                        message = "Invalid token"
                    });
                }

                int userId = int.Parse(userIdClaim.Value);

                var tutor = await db.Tutors
                    .AsNoTracking()
                    .FirstOrDefaultAsync(t => t.UserId == userId);

                if (tutor == null)
                {
                    return Unauthorized(new
                    {
                        success = false,
                        message = "Tutor not found"
                    });
                }

                var notifications = await (
                    from r in db.Requests

                    join s in db.Students
                        on r.StudentId equals s.StudentId

                    join u in db.Users
                        on s.UserId equals u.UserId

                    join c in db.Courses
                        on r.CourseId equals c.CourseId

                    where r.TutorId == tutor.TutorId
                          && r.Status == "RequestedByStudent"
                          && (
                                r.RequestType == "Reschedule" ||
                                r.RequestType == "Preschedule"
                             )

                    orderby r.RequestDate descending

                    select new
                    {
                        // Current request information
                        r.RequestId,
                        r.ParentRequestId,
                        r.RequestType,
                        r.Day,
                        r.Time,
                        r.ClassDate,

                        // Original class date
                        r.OriginalClassDate,

                        r.RequestDate,

                        // Student information
                        StudentName = u.FullName,

                        // Course information
                        c.CourseTitle
                    }
                ).ToListAsync();

                return Ok(new
                {
                    success = true,
                    notifications
                });
            }
            catch (Exception ex)
            {
                return StatusCode(500, new
                {
                    success = false,
                    message = "An error occurred while fetching notifications.",
                    error = ex.Message
                });
            }
        }


        //Accept Re & Pre Schedule Request
        [HttpPut("accept-re-and-pre-schedule-request/{requestId}")]
        [Authorize]
        public async Task<IActionResult> AcceptReandPreScheduleRequest(int requestId)
        {
            var userIdClaim = User.FindFirst(ClaimTypes.NameIdentifier);

            if (userIdClaim == null)
                return Unauthorized(new
                {
                    message = "Invalid token"
                });

            int userId = int.Parse(userIdClaim.Value);

            var tutor = await db.Tutors
                .AsNoTracking()
                .FirstOrDefaultAsync(t => t.UserId == userId);

            if (tutor == null)
                return Unauthorized(new
                {
                    message = "Tutor not found"
                });

            var request = await db.Requests
                .FirstOrDefaultAsync(x =>
                    x.RequestId == requestId
                    && x.TutorId == tutor.TutorId);

            if (request == null)
                return NotFound(new
                {
                    message = "Request not found"
                });

            var parent = await db.Requests
                .FirstOrDefaultAsync(x =>
                    x.RequestId == request.ParentRequestId);

            if (parent != null)
            {
                // Keep the original class marked as superseded so it is
                // never counted again as a class to hold.
                parent.Status = "Rescheduled";
            }

            request.Status = "Accepted";

            await db.SaveChangesAsync();

            return Ok(new
            {
                success = true,
                message = "Request accepted successfully"
            });
        }

        //Reject Re & Pre Schedule Request
        [HttpPut("reject-re-and-pre-schedule-request/{requestId}")]
        [Authorize]
        public async Task<IActionResult> RejectReandPreScheduleRequest(int requestId)
        {
            var userIdClaim = User.FindFirst(ClaimTypes.NameIdentifier);

            if (userIdClaim == null)
                return Unauthorized(new
                {
                    message = "Invalid token"
                });

            int userId = int.Parse(userIdClaim.Value);

            var tutor = await db.Tutors
                .AsNoTracking()
                .FirstOrDefaultAsync(t => t.UserId == userId);

            if (tutor == null)
                return Unauthorized(new
                {
                    message = "Tutor not found"
                });

            var request = await db.Requests
                .FirstOrDefaultAsync(x =>
                    x.RequestId == requestId
                    && x.TutorId == tutor.TutorId);

            if (request == null)
                return NotFound(new
                {
                    message = "Request not found"
                });

            request.Status = "Rejected";

            // RESTORE THE ORIGINAL CLASS:
            // The reschedule/preschedule request was rejected, so the
            // original class (marked "Rescheduled" when the request was
            // created) must come back as an accepted class.
            var parent = await db.Requests
                .FirstOrDefaultAsync(x =>
                    x.RequestId == request.ParentRequestId);

            if (parent != null && parent.Status == "Rescheduled")
            {
                parent.Status = "Accepted";
            }

            await db.SaveChangesAsync();

            return Ok(new
            {
                success = true,
                message = "Request rejected"
            });
        }

        //to get how many notification
        [HttpGet("notification-badge-count")]
        [Authorize]
        public async Task<IActionResult> GetNotificationBadgeCount()
        {
            var userIdClaim = User.FindFirst(ClaimTypes.NameIdentifier);

            if (userIdClaim == null)
                return Unauthorized(new
                {
                    message = "Invalid token"
                });

            int userId = int.Parse(userIdClaim.Value);

            var tutor = await db.Tutors
                .AsNoTracking()
                .FirstOrDefaultAsync(t => t.UserId == userId);

            if (tutor == null)
                return Unauthorized(new
                {
                    message = "Tutor not found"
                });

            var count = await db.Requests.CountAsync(x =>
                x.TutorId == tutor.TutorId
                && x.Status == "RequestedByStudent"
                && (
                    x.RequestType == "Reschedule"
                    || x.RequestType == "Preschedule"
                )
            );

            return Ok(new
            {
                count
            });
        }

        // =========================================================
        // TUTOR PAYMENT LIST
        // =========================================================
        [Authorize]
        [HttpGet("payment-list")]
        public IActionResult PaymentList()
        {
            try
            {
                // =====================================================
                // 1. GET TUTOR USER ID FROM JWT
                // =====================================================

                int userId = int.Parse(
                    User.FindFirst(ClaimTypes.NameIdentifier).Value
                );


                // =====================================================
                // 2. FIND TUTOR
                // =====================================================

                var tutor = db.Tutors
                    .FirstOrDefault(x => x.UserId == userId);

                if (tutor == null)
                {
                    return NotFound(new
                    {
                        message = "Tutor not found"
                    });
                }


                // =====================================================
                // 3. GET PAYMENT LIST
                //
                // IMPORTANT:
                // Received payments are NOT shown in the list.
                // =====================================================

                var payments = (
                    from payment in db.Payments

                    join fee in db.StudentCourseFees
                        on payment.FeeId equals fee.FeeId

                    join student in db.Students
                        on fee.StudentId equals student.StudentId

                    join user in db.Users
                        on student.UserId equals user.UserId

                    join course in db.Courses
                        on fee.CourseId equals course.CourseId

                    where fee.TutorId == tutor.TutorId
                          && payment.TutorStatus != "Received"

                    select new
                    {
                        payment.PaymentId,
                        Student = user.FullName,
                        Course = course.CourseTitle,
                        payment.Amount,
                        payment.PaymentType,
                        payment.ParentStatus,
                        payment.TutorStatus,
                        payment.PaymentDate
                    }
                ).ToList();


                // =====================================================
                // 4. CALCULATE TOTAL COLLECTED
                //
                // Only payments whose TutorStatus is "Received"
                // are counted in TotalCollected.
                // =====================================================

                decimal totalCollected = (
                    from payment in db.Payments

                    join fee in db.StudentCourseFees
                        on payment.FeeId equals fee.FeeId

                    where fee.TutorId == tutor.TutorId
                          && payment.TutorStatus == "Received"

                    select (decimal?)payment.Amount
                ).Sum() ?? 0;


                // =====================================================
                // 5. RETURN BOTH
                // =====================================================

                return Ok(new
                {
                    payments = payments,
                    totalCollected = totalCollected
                });
            }
            catch (Exception ex)
            {
                return StatusCode(500, new
                {
                    message = "Error while loading payment list",
                    error = ex.Message
                });
            }
        }

        //Update Payment status Recieved or Not Recieved 
        [Authorize]
        [HttpPut("payment-status")]
        public IActionResult UpdatePaymentStatus(PaymentStatusModel model)
        {
            var payment = db.Payments
                .FirstOrDefault(x => x.PaymentId == model.PaymentId);

            if (payment == null)
                return NotFound();

            if (model.Status != "Received" &&
                model.Status != "NotReceived")
            {
                return BadRequest("Invalid Status.");
            }

            payment.TutorStatus = model.Status;

            db.SaveChanges();

            return Ok(new
            {
                Message = "Payment Status Updated."
            });
        }

        [Authorize]
        [HttpGet("tutor-course-content/{studentId}/{courseId}")]
        public async Task<IActionResult> GetTutorCourseContent(int studentId, int courseId)
        {
            try
            {
                // =====================================================
                // STEP 1: GET LOGGED-IN USER ID
                // =====================================================

                var userIdClaim =
                    User.FindFirst(ClaimTypes.NameIdentifier)?.Value;

                if (string.IsNullOrEmpty(userIdClaim))
                {
                    return Unauthorized(new
                    {
                        message = "User is not logged in."
                    });
                }

                if (!int.TryParse(userIdClaim, out int userId))
                {
                    return Unauthorized(new
                    {
                        message = "Invalid user ID."
                    });
                }


                // =====================================================
                // STEP 2: FIND TUTOR
                // =====================================================

                var tutor = await db.Tutors
                    .FirstOrDefaultAsync(t => t.UserId == userId);

                if (tutor == null)
                {
                    return NotFound(new
                    {
                        message = "Tutor not found."
                    });
                }


                // =====================================================
                // STEP 3: VERIFY TUTOR + STUDENT + COURSE
                // =====================================================

                bool hasRelationship =
                    await db.Requests.AnyAsync(r =>
                        r.StudentId == studentId &&
                        r.TutorId == tutor.TutorId &&
                        r.CourseId == courseId
                    );

                if (!hasRelationship)
                {
                    return Forbid();
                }


                // =====================================================
                // STEP 4: GET COURSE CONTENT
                // =====================================================

                var content =
                    await db.StudentCourseContents
                    .Where(c =>
                        c.StudentId == studentId &&
                        c.CourseId == courseId)
                    .OrderByDescending(c => c.UploadedDate)
                    .Select(c => new
                    {
                        content_id = c.ContentId,

                        student_id = c.StudentId,

                        course_id = c.CourseId,

                        course_title =
                            c.Course.CourseTitle,

                        title = c.Title,

                        description = c.Description,

                        file_name = c.FileName,

                        file_path = c.FilePath,

                        uploaded_date = c.UploadedDate
                    })
                    .ToListAsync();


                // =====================================================
                // STEP 5: CREATE CORRECT FILE URL
                //
                // IMPORTANT:
                //
                // API:
                // http://192.168.137.1:5000/api
                //
                // Static file:
                // http://192.168.137.1:5000/CourseContent/file.jpg
                //
                // NOT:
                // http://192.168.137.1:5000/api/CourseContent/file.jpg
                // =====================================================

                var result = content.Select(c =>
                {
                    string fileUrl = null;

                    if (!string.IsNullOrWhiteSpace(c.file_path))
                    {
                        string cleanPath = c.file_path
                            .Replace("\\", "/")
                            .TrimStart('/');

                        // -------------------------------------------------
                        // If database contains:
                        //
                        // CourseContent/Student_2_Course_1.jpg
                        //
                        // OR:
                        //
                        // /CourseContent/Student_2_Course_1.jpg
                        // -------------------------------------------------

                        fileUrl =
                            $"{Request.Scheme}://{Request.Host}/{cleanPath}";
                    }
                    else if (!string.IsNullOrWhiteSpace(c.file_name))
                    {
                        // -------------------------------------------------
                        // Fallback if FilePath is empty
                        // -------------------------------------------------

                        string cleanFileName =
                            Uri.EscapeDataString(c.file_name);

                        fileUrl =
                            $"{Request.Scheme}://{Request.Host}/CourseContent/{cleanFileName}";
                    }

                    return new
                    {
                        content_id = c.content_id,

                        student_id = c.student_id,

                        course_id = c.course_id,

                        course_title = c.course_title,

                        title = c.title,

                        description = c.description,

                        file_name = c.file_name,

                        file_path = c.file_path,

                        // NEW:
                        // Correct URL for opening file
                        file_url = fileUrl,

                        uploaded_date = c.uploaded_date
                    };
                }).ToList();


                // =====================================================
                // STEP 6: RETURN RESPONSE
                // =====================================================

                return Ok(new
                {
                    status = "Success",

                    message =
                        result.Count > 0
                            ? "Course content found."
                            : "No course content uploaded yet.",

                    count = result.Count,

                    data = result
                });
            }
            catch (Exception ex)
            {
                return StatusCode(500, new
                {
                    message =
                        "Error: " +
                        (ex.InnerException?.Message ?? ex.Message)
                });
            }
        }



        // ============================================================
        // 2. NORMALIZE DAY
        // Handles Mon vs Monday, Sat vs Saturday, etc.
        // ============================================================

        private string NormalizeDay(string day)
        {
            if (string.IsNullOrWhiteSpace(day))
                return "";

            string value = day.Trim().ToLowerInvariant();

            switch (value)
            {
                case "mon":
                case "monday":
                    return "monday";

                case "tue":
                case "tues":
                case "tuesday":
                    return "tuesday";

                case "wed":
                case "wednesday":
                    return "wednesday";

                case "thu":
                case "thur":
                case "thurs":
                case "thursday":
                    return "thursday";

                case "fri":
                case "friday":
                    return "friday";

                case "sat":
                case "saturday":
                    return "saturday";

                case "sun":
                case "sunday":
                    return "sunday";

                default:
                    return value;
            }
        }


        // ============================================================
        // 3. NORMALIZE TIME
        // Handles spaces, capitalization and dash differences.
        // ============================================================

        private string NormalizeTime(string time)
        {
            if (string.IsNullOrWhiteSpace(time))
                return "";

            return time
                .Trim()
                .ToLowerInvariant()
                .Replace(" ", "")
                .Replace("–", "-")
                .Replace("—", "-");
        }

        private string NormalizePlanDay(string? day)
        {
            if (string.IsNullOrWhiteSpace(day))
                return "";

            string value = day.Trim().ToLower();

            return value switch
            {
                "monday" => "mon",
                "mon" => "mon",

                "tuesday" => "tue",
                "tue" => "tue",
                "tues" => "tue",

                "wednesday" => "wed",
                "wed" => "wed",

                "thursday" => "thu",
                "thu" => "thu",
                "thur" => "thu",
                "thurs" => "thu",

                "friday" => "fri",
                "fri" => "fri",

                "saturday" => "sat",
                "sat" => "sat",

                "sunday" => "sun",
                "sun" => "sun",

                _ => value.Length >= 3 ? value.Substring(0, 3) : value
            };
        }

        private string NormalizePlanTime(string? time)
        {
            if (string.IsNullOrWhiteSpace(time))
                return "";

            return time
                .Replace(" ", "")
                .ToLower();
        }

        private DateOnly GetPlanDateForDay(DateOnly fromDate, string day)
        {
            string normalizedDay = NormalizePlanDay(day);

            DayOfWeek targetDay = normalizedDay switch
            {
                "mon" => DayOfWeek.Monday,
                "tue" => DayOfWeek.Tuesday,
                "wed" => DayOfWeek.Wednesday,
                "thu" => DayOfWeek.Thursday,
                "fri" => DayOfWeek.Friday,
                "sat" => DayOfWeek.Saturday,
                "sun" => DayOfWeek.Sunday,

                _ => throw new Exception("Invalid schedule day: " + day)
            };

            int daysToAdd =
                ((int)targetDay - (int)fromDate.DayOfWeek + 7) % 7;

            return fromDate.AddDays(daysToAdd);
        }

        // =========================================================
        // Parses a time range string like "4:00-5:00 pm" into
        // start/end TimeOfDay values. Used to match the weekly
        // slots stored in Request_Slot (start/end TIME columns)
        // against the schedule strings.
        // =========================================================

        private bool TryParsePlanTimeRange(string? timeRange, out TimeSpan startTime, out TimeSpan endTime)
        {
            startTime = TimeSpan.Zero;
            endTime = TimeSpan.Zero;

            if (string.IsNullOrWhiteSpace(timeRange))
            {
                return false;
            }

            string value =
                timeRange
                    .Trim()
                    .ToLower()
                    .Replace(" ", "");


            // =====================================================
            // EXAMPLE:
            // 4:00-5:00pm
            // =====================================================

            var parts =
                value.Split(
                    '-',
                    StringSplitOptions.RemoveEmptyEntries);

            if (parts.Length != 2)
            {
                return false;
            }


            string startPart = parts[0];
            string endPart = parts[1];


            // =====================================================
            // IF AM/PM ONLY EXISTS ON END TIME
            //
            // 4:00-5:00pm
            //
            // APPLY SAME AM/PM TO START
            // =====================================================

            bool endHasAm =
                endPart.Contains("am");

            bool endHasPm =
                endPart.Contains("pm");

            bool startHasAm =
                startPart.Contains("am");

            bool startHasPm =
                startPart.Contains("pm");


            if (!startHasAm &&
                !startHasPm &&
                (endHasAm || endHasPm))
            {
                startPart +=
                    endHasAm ? "am" : "pm";
            }


            // =====================================================
            // ADD SPACE BEFORE AM/PM
            // =====================================================

            startPart =
                startPart
                    .Replace("am", " am")
                    .Replace("pm", " pm")
                    .Trim();

            endPart =
                endPart
                    .Replace("am", " am")
                    .Replace("pm", " pm")
                    .Trim();


            // =====================================================
            // PARSE START
            // =====================================================

            if (!DateTime.TryParse(
                    startPart,
                    out DateTime startDateTime))
            {
                return false;
            }


            // =====================================================
            // PARSE END
            // =====================================================

            if (!DateTime.TryParse(
                    endPart,
                    out DateTime endDateTime))
            {
                return false;
            }


            startTime =
                startDateTime.TimeOfDay;

            endTime =
                endDateTime.TimeOfDay;


            // =====================================================
            // VALID RANGE
            // =====================================================

            if (startTime >= endTime)
            {
                return false;
            }


            return true;
        }

        [Authorize]
        [HttpPost("save-payment-account")]
        public async Task<IActionResult> SavePaymentAccount([FromBody] SaveTutorPaymentAccountDTO model)
        {
            if (model == null ||
                string.IsNullOrWhiteSpace(model.BankName) ||
                string.IsNullOrWhiteSpace(model.AccountHolderName) ||
                string.IsNullOrWhiteSpace(model.AccountNumber))
            {
                return BadRequest(new { message = "All bank account fields are required." });
            }

            string accountType = model.AccountType.Trim();

            if (accountType != "Bank" && accountType != "MobileWallet")
                return BadRequest(new { message = "Account type must be Bank or MobileWallet." });

            if (!int.TryParse(User.FindFirst(ClaimTypes.NameIdentifier)?.Value, out int userId))
                return Unauthorized(new { message = "Invalid login." });

            var tutor = await db.Tutors.FirstOrDefaultAsync(t => t.UserId == userId);

            if (tutor == null)
                return NotFound(new { message = "Tutor profile not found." });

            var account = await db.TutorPaymentAccounts
                .FirstOrDefaultAsync(a => a.TutorId == tutor.TutorId && a.IsActive);

            if (account == null)
            {
                account = new TutorPaymentAccount
                {
                    TutorId = tutor.TutorId,
                    CreatedAt = DateTime.UtcNow,
                    IsActive = true
                };

                db.TutorPaymentAccounts.Add(account);
            }

            account.BankName = model.BankName.Trim();
            account.AccountHolderName = model.AccountHolderName.Trim();
            account.AccountNumber = model.AccountNumber.Trim();
            account.AccountType = accountType;
            account.UpdatedAt = DateTime.UtcNow;
            account.IsActive = true;

            await db.SaveChangesAsync();

            return Ok(new
            {
                message = "Payment account saved successfully.",
                accountId = account.AccountId,
                bankName = account.BankName,
                accountHolderName = account.AccountHolderName,
                accountNumber = account.AccountNumber,
                accountType = account.AccountType,
                isActive = account.IsActive
            });
        }


        [Authorize]
        [HttpGet("my-payment-account")]
        public async Task<IActionResult> GetMyPaymentAccount()
        {
            if (!int.TryParse(User.FindFirst(ClaimTypes.NameIdentifier)?.Value, out int userId))
                return Unauthorized(new { message = "Invalid login." });

            var tutor = await db.Tutors.FirstOrDefaultAsync(t => t.UserId == userId);

            if (tutor == null)
                return NotFound(new { message = "Tutor profile not found." });

            var account = await db.TutorPaymentAccounts
                .Where(a => a.TutorId == tutor.TutorId && a.IsActive)
                .Select(a => new
                {
                    a.AccountId,
                    a.BankName,
                    a.AccountHolderName,
                    a.AccountNumber,
                    a.AccountType,
                    a.IsActive,
                    a.CreatedAt,
                    a.UpdatedAt
                })
                .FirstOrDefaultAsync();

            if (account == null)
                return NotFound(new { message = "You have not added a payment account yet." });

            return Ok(account);
        }


        [Authorize]
        [HttpGet("payment-submissions")]
        public async Task<IActionResult> GetPaymentSubmissions()
        {
            if (!int.TryParse(User.FindFirst(ClaimTypes.NameIdentifier)?.Value, out int userId))
                return Unauthorized(new { message = "Invalid login." });

            var tutor = await db.Tutors.FirstOrDefaultAsync(t => t.UserId == userId);

            if (tutor == null)
                return NotFound(new { message = "Tutor profile not found." });

            var payments = await (
                from p in db.Payments
                join fee in db.StudentCourseFees on p.FeeId equals fee.FeeId
                join student in db.Students on fee.StudentId equals student.StudentId
                join studentUser in db.Users on student.UserId equals studentUser.UserId
                where fee.TutorId == tutor.TutorId
                orderby p.PaymentDate descending
                select new
                {
                    p.PaymentId,
                    p.FeeId,
                    p.Amount,
                    p.PaymentType,
                    p.PaymentDate,
                    p.PaymentStatus,
                    p.TransactionReference,
                    p.PaymentProofPath,
                    p.RejectionReason,
                    p.ReviewedAt,
                    p.PaidToBankName,
                    p.PaidToAccountHolder,
                    p.PaidToAccountNumber,
                    studentId = student.StudentId,
                    studentName = studentUser.FullName,
                    fee.TotalFee
                }
            ).ToListAsync();

            return Ok(new
            {
                totalPayments = payments.Count,
                payments
            });
        }


        [Authorize]
        [HttpPut("review-payment")]
        public async Task<IActionResult> ReviewPayment([FromBody] ReviewPaymentDTO model)
        {
            if (model == null || model.PaymentId <= 0)
                return BadRequest(new { message = "Valid payment ID is required." });

            if (!int.TryParse(User.FindFirst(ClaimTypes.NameIdentifier)?.Value, out int userId))
                return Unauthorized(new { message = "Invalid login." });

            string status = model.Status?.Trim() ?? "";

            if (status != "Accepted" && status != "Rejected")
                return BadRequest(new { message = "Status must be Accepted or Rejected." });

            if (status == "Rejected" && string.IsNullOrWhiteSpace(model.RejectionReason))
                return BadRequest(new { message = "A rejection reason is required." });

            var tutor = await db.Tutors.FirstOrDefaultAsync(t => t.UserId == userId);

            if (tutor == null)
                return NotFound(new { message = "Tutor profile not found." });

            await using var transaction = await db.Database.BeginTransactionAsync(
                System.Data.IsolationLevel.Serializable);

            try
            {
                var payment = await (
                    from p in db.Payments
                    join fee in db.StudentCourseFees on p.FeeId equals fee.FeeId
                    where p.PaymentId == model.PaymentId
                          && fee.TutorId == tutor.TutorId
                    select new { Payment = p, Fee = fee }
                ).FirstOrDefaultAsync();

                if (payment == null)
                {
                    await transaction.RollbackAsync();
                    return NotFound(new { message = "Payment not found for your account." });
                }

                var record = payment.Payment;
                var feeRecord = payment.Fee;

                if (record.PaymentStatus != "Pending")
                {
                    await transaction.RollbackAsync();

                    return BadRequest(new
                    {
                        message = $"This payment has already been {record.PaymentStatus.ToLower()}."
                    });
                }

                if (status == "Accepted")
                {
                    decimal acceptedAmount = await db.Payments
                        .Where(p => p.FeeId == record.FeeId &&
                                    p.PaymentStatus == "Accepted" &&
                                    p.PaymentId != record.PaymentId)
                        .SumAsync(p => (decimal?)p.Amount ?? 0m);

                    decimal remaining = feeRecord.TotalFee - acceptedAmount;

                    if ((record.Amount ?? 0m) > remaining)
                    {
                        await transaction.RollbackAsync();

                        return BadRequest(new
                        {
                            message = "This payment would exceed the remaining fee.",
                            totalFee = feeRecord.TotalFee,
                            totalAccepted = acceptedAmount,
                            remaining
                        });
                    }

                    record.PaymentStatus = "Accepted";
                    record.TutorStatus = "Received";
                    record.RejectionReason = null;
                }
                else
                {
                    record.PaymentStatus = "Rejected";
                    record.TutorStatus = "NotReceived";
                    record.RejectionReason = model.RejectionReason!.Trim();
                }

                record.ReviewedByTutorId = tutor.TutorId;
                record.ReviewedAt = DateTime.UtcNow;

                await db.SaveChangesAsync();
                await transaction.CommitAsync();

                return Ok(new
                {
                    message = status == "Accepted"
                        ? "Payment accepted successfully."
                        : "Payment rejected successfully.",
                    paymentId = record.PaymentId,
                    status = record.PaymentStatus,
                    rejectionReason = record.RejectionReason,
                    reviewedAt = record.ReviewedAt
                });
            }
            catch (Exception ex)
            {
                await transaction.RollbackAsync();

                return StatusCode(500, new
                {
                    message = "An error occurred while reviewing the payment.",
                    error = ex.Message
                });
            }
        }

        [Authorize]
        [HttpPut("update-payment-account")]
        public async Task<IActionResult> UpdatePaymentAccount([FromBody] UpdatePaymentAccountDTO dto)
        {
            try
            {
                int userId = int.Parse(
                    User.FindFirst(ClaimTypes.NameIdentifier)!.Value);

                var tutor = await db.Tutors
                    .FirstOrDefaultAsync(x => x.UserId == userId);

                if (tutor == null)
                    return NotFound("Tutor not found.");

                var account = await db.TutorPaymentAccounts
                    .FirstOrDefaultAsync(x =>
                        x.TutorId == tutor.TutorId &&
                        x.IsActive);

                if (account == null)
                    return NotFound("Active payment account not found.");

                if (dto.AccountType != "Bank" &&
                    dto.AccountType != "MobileWallet")
                {
                    return BadRequest("AccountType must be Bank or MobileWallet.");
                }

                account.BankName = dto.BankName.Trim();
                account.AccountHolderName = dto.AccountHolderName.Trim();
                account.AccountNumber = dto.AccountNumber.Trim();
                account.AccountType = dto.AccountType;
                account.UpdatedAt = DateTime.UtcNow;

                await db.SaveChangesAsync();

                return Ok(new
                {
                    message = "Payment account updated successfully.",
                    account
                });
            }
            catch (Exception ex)
            {
                return StatusCode(500, new
                {
                    message = "Error updating payment account.",
                    error = ex.Message
                });
            }
        }


        // =====================================================
        // DELETE TUTOR BANK ACCOUNT (SOFT DELETE)
        // DELETE: api/Tutor/delete-payment-account
        // =====================================================

        [Authorize]
        [HttpDelete("delete-payment-account")]
        public async Task<IActionResult> DeletePaymentAccount()
        {
            try
            {
                int userId = int.Parse(
                    User.FindFirst(ClaimTypes.NameIdentifier)!.Value);

                var tutor = await db.Tutors
                    .FirstOrDefaultAsync(x => x.UserId == userId);

                if (tutor == null)
                    return NotFound("Tutor not found.");

                var account = await db.TutorPaymentAccounts
                    .FirstOrDefaultAsync(x =>
                        x.TutorId == tutor.TutorId &&
                        x.IsActive);

                if (account == null)
                    return NotFound("Active payment account not found.");

                // Soft delete: preserve historical payment records.
                account.IsActive = false;
                account.UpdatedAt = DateTime.UtcNow;

                await db.SaveChangesAsync();

                return Ok(new
                {
                    message = "Payment account deactivated successfully."
                });
            }
            catch (Exception ex)
            {
                return StatusCode(500, new
                {
                    message = "Error deleting payment account.",
                    error = ex.Message
                });
            }
        }


        //Dto stand for (Data Transfer Object)
        public class SaveScheduleDto
        {
            public string? TeachType { get; set; }

            public DateOnly? StartDate { get; set; }

            public DateOnly? EndDate { get; set; }

            public List<SlotDto> Slots { get; set; } = new();
        }

        public class SlotDto
        {
            public string Day { get; set; } = string.Empty;

            public string Time { get; set; } = string.Empty;
        }

        //See student Request
        public class TutorRequestDto
        {
            public int request_id { get; set; }
            public string student_name { get; set; }
            public string course_name { get; set; }
            public string request_date { get; set; }
            public string status { get; set; }
        }

        //Tutor today classes
        public class TodayClassDto
        {
            public int request_id { get; set; }
            public string student_name { get; set; }
            public string course_name { get; set; }
            public string time { get; set; }
            public string date { get; set; }
        }

        //Tutor Add courses
        public class TutorCourseGradeDto
        {
            public int CourseId { get; set; }
            public string Grade { get; set; }   // A, B, C, D, F
            public decimal HourlyRate { get; set; }
            public string Institute { get; set; }
        }

        //to get all course
        public class CourseDto
        {
            public int course_id { get; set; }
            public string course_name { get; set; }
        }

        public class UpdatePaymentAccountDTO
        {
            [Required]
            public string BankName { get; set; } = null!;

            [Required]
            public string AccountHolderName { get; set; } = null!;

            [Required]
            public string AccountNumber { get; set; } = null!;

            [Required]
            public string AccountType { get; set; } = "Bank";
        }

        public class UpdatePaymentDTO
        {
            [Required]
            [Range(1, 100000000)]
            public decimal Amount { get; set; }

            public string? TransactionReference { get; set; }

            // Optional: new proof upload
            public IFormFile? PaymentProof { get; set; }
        }
        public class AddTutorCoursesDto
        {
            public List<TutorCourseItemDto> Courses { get; set; }
                = new List<TutorCourseItemDto>();
        }

        public class TutorCourseItemDto
        {
            public int CourseId { get; set; }

            public string Grade { get; set; }

            public string Institute { get; set; }

            public string PreviousTeacher { get; set; }

            public string PreviousTeacherInstitute { get; set; }

            public int? StudyYear { get; set; }

            public decimal HourlyRate { get; set; }

            // Required only for programming subjects.
            public string? ProgrammingLanguage { get; set; }

            // Required only when Admin enables the lab component.
            public bool? LabCompleted { get; set; }

            public IFormFile? TranscriptFile { get; set; }
        }

        public class TutorClassDto
        {
            public int request_id { get; set; }
            public string student_name { get; set; }
            public string course_name { get; set; }
            public string day { get; set; }
            public string time { get; set; }
            public string date { get; set; }
        }

        //For Tutor Dashboard
        public class TutorDashboardDto
        {
            public int TotalClasses { get; set; }
            public List<TutorStudentClassDto> Students { get; set; } = new();
        }

        public class TutorStudentClassDto
        {
            public int StudentId { get; set; }
            public string StudentName { get; set; } = "";
            public int TotalClasses { get; set; }
            public List<ClassDetailDto> Classes { get; set; } = new();
        }

        public class ClassDetailDto
        {
            public int RequestId { get; set; }
            public DateOnly? ClassDate { get; set; }
            public string? Time { get; set; }
            public string? RequestType { get; set; }
            public string? Status { get; set; }
        }

        // Course Mark as Done DTO
        public class MarkCourseDoneRequest
        {
            public int StudentId { get; set; }
            public int CourseId { get; set; }
            public string? Grade { get; set; }
        }

        //Get Student studying the course from the logined tutor
        public class TutorStudentCourseDto
        {
            public int StudentId { get; set; }

            public string StudentName { get; set; }

            public int CourseId { get; set; }

            public string CourseName { get; set; }

            public bool IsCompleted { get; set; }

            public DateTime? CompletedDate { get; set; }

            public bool FeedbackGiven { get; set; }
        }

        //Complete Course
        public class CompleteCourseRequest
        {
            public int CourseId { get; set; }
        }

        //Give Feedback
        public class TutorFeedbackRequest
        {
            public int StudentId { get; set; }

            public int CourseId { get; set; }

            public int Rating { get; set; }

            public string Comment { get; set; }
        }

        public class PaymentStatusModel
        {
            public int PaymentId { get; set; }
            public string Status { get; set; } // Received / NotReceived
        }

        public class RescheduleRequestDto
        {
            public int ParentRequestId { get; set; }

            public DateTime NewClassDate { get; set; }

            public string Day { get; set; }

            public string Time { get; set; }
        }

        // DTO for POST /Tutor/reschedule (auto re-schedule)
        public class RescheduleRequestIdDto
        {
            public int RequestId { get; set; }
        }

        // DTO for POST /Tutor/manual-schedule (manual re-schedule fallback)
        public class ManualScheduleDto
        {
            public int RequestId { get; set; }

            public string? Day { get; set; }

            public string? Time { get; set; }

            public DateTime? ClassDate { get; set; }

            public string? RequestType { get; set; }
        }

        public class AvailableSlotDto
        {
            public string Day { get; set; }

            public string Time { get; set; }

            public DateTime ClassDate { get; set; }
        }

        public class EditTutorProfileDTO
        {
            public string FullName { get; set; }

            public string Phone { get; set; }

            public string Cnic { get; set; }

            public int? Experience { get; set; }

            public string? Qualification { get; set; }

            public int? Radius { get; set; }
        }

        public class UploadTranscriptRequest
        {
            public IFormFile File { get; set; }
        }
        public class SaveTutorPaymentAccountDTO
        {
            [Required]
            public string BankName { get; set; } = "";

            [Required]
            public string AccountHolderName { get; set; } = "";

            [Required]
            public string AccountNumber { get; set; } = "";

            [Required]
            public string AccountType { get; set; } = "Bank";
        }

        public class SubmitPaymentDTO
        {
            [Required]
            public int FeeId { get; set; }

            [Range(typeof(decimal), "0.01", "999999999")]
            public decimal Amount { get; set; }

            [Required]
            public string TransactionReference { get; set; } = "";

            public IFormFile? ProofFile { get; set; }
        }

        public class ReviewPaymentDTO
        {
            [Required]
            public int PaymentId { get; set; }

            // Accepted or Rejected
            [Required]
            public string Status { get; set; } = "";

            public string? RejectionReason { get; set; }
        }

    }
}