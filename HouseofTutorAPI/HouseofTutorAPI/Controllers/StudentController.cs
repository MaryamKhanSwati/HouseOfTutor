using HouseofTutorAPI.Models;
using HouseofTutorAPI.Services;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using System.ComponentModel.DataAnnotations;
using System.IdentityModel.Tokens.Jwt;
using System.Net.Http.Json;
using System.Linq;
using System.Security.Claims;
using static System.Runtime.InteropServices.JavaScript.JSType;


namespace HouseofTutorAPI.Controllers
{
    [Route("api/[controller]")]
    [ApiController]
    [Authorize]
    public class StudentController : ControllerBase
    {
        private readonly HouseofTutorContext db;
        private readonly IWebHostEnvironment _environment;
        private readonly CourseLeaveService _courseLeaveService;
        private readonly NotificationService _notificationService;
        private readonly ITravelTimeService _travelTimeService;

        public StudentController(
            HouseofTutorContext _db,
            IWebHostEnvironment environment,
            CourseLeaveService courseLeaveService,
            NotificationService notificationService,
            ITravelTimeService travelTimeService)
        {
            db = _db;
            _environment = environment;
            _courseLeaveService = courseLeaveService;
            _notificationService = notificationService;
            _travelTimeService = travelTimeService;
        }

        //Save Schedule like Tutor(Multiple)
        [Authorize]
        [HttpPost("save-student-schedule")]
        public async Task<IActionResult> SaveStudentSchedule([FromBody] StudentSaveScheduleDto dto)
        {
            // ====================================================
            // VALIDATE DTO
            // ====================================================
            if (dto == null)
            {
                return BadRequest(new
                {
                    message = "No data provided"
                });
            }

            // ====================================================
            // GET USER
            // ====================================================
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

            var student = await db.Students
                .FirstOrDefaultAsync(s =>
                    s.UserId == userId);

            if (student == null)
            {
                return NotFound(new
                {
                    message = "Student not found"
                });
            }

            // ====================================================
            // REMOVE OLD SCHEDULES
            // ====================================================
            var oldSchedules = await db.StudentSchedules
                .Where(s => s.StudentId == student.StudentId)
                .ToListAsync();

            if (oldSchedules.Any())
            {
                db.StudentSchedules.RemoveRange(oldSchedules);
                await db.SaveChangesAsync();
            }

            // ====================================================
            // VALIDATION
            // ====================================================
            if (dto.slots == null || dto.slots.Count == 0)
            {
                return BadRequest(new
                {
                    message = "Please select schedule slots"
                });
            }

            var newSchedules = new List<StudentSchedule>();

            // ====================================================
            // SPECIFIC TIME
            // ====================================================
            if (dto.availabilityType?.ToLower() == "specific")
            {
                if (dto.startDate == null ||
                    dto.endDate == null)
                {
                    return BadRequest(new
                    {
                        message =
                            "Start date and End date required"
                    });
                }

                foreach (var slot in dto.slots)
                {
                    newSchedules.Add(new StudentSchedule
                    {
                        StudentId = student.StudentId,

                        Day = slot.day.Trim(),
                        Time = slot.time.Trim(),

                        StartDate = dto.startDate,
                        EndDate = dto.endDate,

                        Type = "Specific Time"
                    });
                }
            }

            // ====================================================
            // FULL TIME
            // ====================================================
            else
            {
                foreach (var slot in dto.slots)
                {
                    newSchedules.Add(new StudentSchedule
                    {
                        StudentId = student.StudentId,

                        Day = slot.day.Trim(),
                        Time = slot.time.Trim(),

                        StartDate = null,
                        EndDate = null,

                        Type = "Full Time"
                    });
                }
            }

            // ====================================================
            // SAVE NEW SCHEDULE
            // ====================================================
            await db.StudentSchedules
                .AddRangeAsync(newSchedules);

            await db.SaveChangesAsync();

            return Ok(new
            {
                message =
                    "Student schedule updated successfully",

                total = newSchedules.Count
            });
        }

        [Authorize]
        [HttpGet("get-student-schedules")]
        public async Task<IActionResult> GetStudentSchedules()
        {
            try
            {
                var userIdClaim = User.FindFirst(ClaimTypes.NameIdentifier);

                if (userIdClaim == null)
                {
                    return Unauthorized(new { message = "Invalid token" });
                }

                int userId = int.Parse(userIdClaim.Value);

                var student = await db.Students
                    .AsNoTracking()
                    .FirstOrDefaultAsync(s => s.UserId == userId);

                if (student == null)
                {
                    return NotFound(new { message = "Student not found" });
                }

                var schedules = await db.StudentSchedules
                    .AsNoTracking()
                    .Where(s => s.StudentId == student.StudentId)
                    .ToListAsync();

                var requests = await db.Requests
                    .AsNoTracking()
                    .Where(r =>
                        r.StudentId == student.StudentId &&
                        r.Status == "Accepted")
                    .ToListAsync();

                // Normalize day names: Monday = Mon, Tuesday = Tue, etc.
                static string NormalizeDay(string day)
                {
                    if (string.IsNullOrWhiteSpace(day))
                        return "";

                    string value = day.Trim().ToLower();

                    if (value.StartsWith("mon")) return "mon";
                    if (value.StartsWith("tue")) return "tue";
                    if (value.StartsWith("wed")) return "wed";
                    if (value.StartsWith("thu")) return "thu";
                    if (value.StartsWith("fri")) return "fri";
                    if (value.StartsWith("sat")) return "sat";
                    if (value.StartsWith("sun")) return "sun";

                    return value;
                }

                static string NormalizeTime(string raw)
                {
                    if (string.IsNullOrWhiteSpace(raw))
                        return "";

                    string value = raw.Trim();

                    // Remove a day prefix if present, e.g. Fri, 10:00-11:00 am
                    int commaIndex = value.IndexOf(", ");

                    if (commaIndex >= 0)
                        value = value.Substring(commaIndex + 2).Trim();

                    return System.Text.RegularExpressions.Regex
                        .Replace(value.ToLower(), @"\s+", "")
                        .Replace("–", "-")
                        .Replace("—", "-");
                }

                var result = schedules.Select(schedule =>
                {
                    string scheduleDay = NormalizeDay(schedule.Day);
                    string scheduleTime = NormalizeTime(schedule.Time);

                    var classRequest = requests.FirstOrDefault(r =>
                        NormalizeDay(r.Day) == scheduleDay &&
                        NormalizeTime(r.Time) == scheduleTime
                    );

                    string slotStatus = "green";

                    if (classRequest != null)
                    {
                        string requestType =
                            (classRequest.RequestType ?? "").Trim();

                        if (
                            requestType.Equals(
                                "Reschedule",
                                StringComparison.OrdinalIgnoreCase
                            ) ||
                            requestType.Equals(
                                "Preschedule",
                                StringComparison.OrdinalIgnoreCase
                            )
                        )
                        {
                            slotStatus = "yellow";
                        }
                        else
                        {
                            slotStatus = "red";
                        }
                    }

                    return new
                    {
                        id = schedule.ScheduleId,
                        day = schedule.Day,
                        time = schedule.Time,
                        startDate = schedule.StartDate,
                        endDate = schedule.EndDate,
                        type = schedule.Type,

                        slot_status = slotStatus,
                        request_type = classRequest?.RequestType,
                        request_id = classRequest?.RequestId
                    };
                }).ToList();

                return Ok(result);
            }
            catch (Exception ex)
            {
                return StatusCode(500, new
                {
                    message = ex.Message
                });
            }
        }

        //Get The Schedule from Database to show in DropDown
        [Authorize]
        [HttpGet("get-student-schedule")]
        public async Task<IActionResult> GetStudentSchedule()
        {
            try
            {
                var userIdClaim = User.FindFirst(ClaimTypes.NameIdentifier);

                if (userIdClaim == null)
                    return Unauthorized(new { message = "Invalid token" });

                int userId = int.Parse(userIdClaim.Value);

                var student = await db.Students
                    .FirstOrDefaultAsync(s => s.UserId == userId);

                if (student == null)
                    return NotFound(new { message = "Student not found" });

                var schedules = await db.StudentSchedules
                    .Where(s => s.StudentId == student.StudentId)
                    .Select(s => new
                    {
                        day = s.Day,
                        time = s.Time
                    })
                    .OrderBy(s => s.day)
                    .ThenBy(s => s.time)
                    .ToListAsync();

                return Ok(new
                {
                    success = true,
                    message = "Student schedule fetched successfully",
                    data = schedules
                });
            }
            catch (Exception ex)
            {
                return StatusCode(500, new
                {
                    success = false,
                    message = "Error fetching schedule",
                    error = ex.Message
                });
            }
        }

        [Authorize]
        [HttpGet("my-courses-for-student-add-courses")] // get courses of student  for frontend (StudentAddCourses)
        public async Task<IActionResult> GetStudentCoursesForStudentAddCourses()
        {
            var userIdClaim = User.FindFirst(ClaimTypes.NameIdentifier)
                              ?? User.FindFirst("sub");

            if (userIdClaim == null)
                return Unauthorized(new { message = "Invalid token" });

            int userId = int.Parse(userIdClaim.Value);

            var student = await db.Students
                .FirstOrDefaultAsync(s => s.UserId == userId);

            if (student == null)
                return NotFound(new { message = "Student not found" });

            var courses = await db.StudentCourses
                .Where(sc => sc.StudentId == student.StudentId)
                .Select(sc => new
                {
                    course_id = sc.Course.CourseId,
                    course_name = sc.Course.CourseTitle,
                    selected_plan_type = sc.SelectedPlanType,
                    selected_duration_weeks = sc.SelectedDurationWeeks,
                    selected_classes_per_week = sc.SelectedClassesPerWeek,
                    selected_total_classes = sc.SelectedTotalClasses
                })
                .ToListAsync();

            return Ok(courses);
        }

        [Authorize]
        [HttpGet("my-courses")] // get courses of student which Class is not Accepted and for frontend (StudentCourses)
        public async Task<IActionResult> GetStudentCourses()
        {
            var userIdClaim = User.FindFirst(ClaimTypes.NameIdentifier)
                              ?? User.FindFirst("sub");

            if (userIdClaim == null)
                return Unauthorized(new { message = "Invalid token" });

            int userId = int.Parse(userIdClaim.Value);

            var student = await db.Students
                .FirstOrDefaultAsync(s => s.UserId == userId);

            if (student == null)
                return NotFound(new { message = "Student not found" });

            var courses = await db.StudentCourses
                .Where(sc => sc.StudentId == student.StudentId)

                // Hide courses whose request has already been Accepted
                .Where(sc => !db.Requests.Any(r =>
                    r.StudentId == student.StudentId &&
                    r.CourseId == sc.CourseId &&
                    r.Status == "Accepted"))

                .Include(sc => sc.Course)
                .Select(sc => new
                {
                    course_id = sc.Course.CourseId,
                    course_name = sc.Course.CourseTitle,
                    selected_plan_type = sc.SelectedPlanType,
                    selected_duration_weeks = sc.SelectedDurationWeeks,
                    selected_classes_per_week = sc.SelectedClassesPerWeek,
                    selected_total_classes = sc.SelectedTotalClasses
                })
                .ToListAsync();

            return Ok(courses);
        }

        [Authorize]// GET ALL COURSES WITH SEARCH BY COURSE NAME OR COURSE CODE
        [HttpGet("all-courses")]
        public async Task<IActionResult> GetAllCourses([FromQuery] string? search = null)
        {
            try
            {
                var userIdClaim = User.FindFirst(ClaimTypes.NameIdentifier)
                                  ?? User.FindFirst("sub");

                if (userIdClaim == null)
                    return Unauthorized(new
                    {
                        success = false,
                        message = "Invalid token"
                    });

                int userId = int.Parse(userIdClaim.Value);

                var student = await db.Students
                    .FirstOrDefaultAsync(s => s.UserId == userId);

                if (student == null)
                    return NotFound(new
                    {
                        success = false,
                        message = "Student not found"
                    });

                // Get courses already selected by student
                var selectedCourseIds = await db.StudentCourses
                    .Where(sc => sc.StudentId == student.StudentId)
                    .Select(sc => sc.CourseId)
                    .ToListAsync();

                // Get courses excluding already selected courses
                var query = db.Courses
                    .Where(c => !selectedCourseIds.Contains(c.CourseId));

                // Search by Course Name OR Course Code
                if (!string.IsNullOrWhiteSpace(search))
                {
                    search = search.Trim();

                    query = query.Where(c =>
                        (c.CourseTitle != null &&
                         c.CourseTitle.Contains(search))
                        ||
                        c.CourseCodes.Any(cc =>
                            cc.CourseCode1.Contains(search))
                    );
                }

                // Return course details with all associated codes
                var courses = await query
                    .OrderBy(c => c.CourseTitle)
                    .Select(c => new
                    {
                        course_id = c.CourseId,

                        course_name = c.CourseTitle,

                        course_codes = c.CourseCodes
                            .Select(cc => new
                            {
                                course_code_id = cc.CourseCodeId,
                                course_code = cc.CourseCode1,
                                institute = cc.Institute,
                                program = cc.Program,
                                description = cc.Description
                            })
                            .ToList()
                    })
                    .ToListAsync();

                return Ok(new
                {
                    success = true,
                    message = "Courses fetched successfully",
                    total = courses.Count,
                    data = courses
                });
            }
            catch (Exception ex)
            {
                return StatusCode(500, new
                {
                    success = false,
                    message = "Error fetching courses",
                    error = ex.Message
                });
            }
        }


        // Enroll a student in a course with one of the supported 16-class plans.
        [Authorize]
        [HttpPost("add-courses")]
        public async Task<IActionResult> AddStudentCourses([FromBody] AddStudentCoursesDto dto)
        {
            if (dto?.courseIds == null || dto.courseIds.Count == 0 || dto.courseIds.Any(id => id <= 0))
                return BadRequest(new { message = "Select at least one valid course." });

            var planKey = dto.planKey?.Trim().ToLowerInvariant();
            var plan = planKey switch
            {
                "normal" => (Type: "Normal", Weeks: 16, ClassesPerWeek: 1),
                "fast8" => (Type: "Accelerated", Weeks: 8, ClassesPerWeek: 2),
                "fast4" => (Type: "Accelerated", Weeks: 4, ClassesPerWeek: 4),
                _ => (Type: "", Weeks: 0, ClassesPerWeek: 0)
            };
            if (plan.Weeks == 0)
                return BadRequest(new { message = "Choose Normal (16/1), Fast Track (8/2), or Fast Track (4/4)." });

            var userIdClaim = User.FindFirst(ClaimTypes.NameIdentifier) ?? User.FindFirst("sub");
            if (!int.TryParse(userIdClaim?.Value, out var userId))
                return Unauthorized(new { message = "Invalid token." });
            var student = await db.Students.FirstOrDefaultAsync(x => x.UserId == userId);
            if (student == null)
                return NotFound(new { message = "Student not found." });

            var ids = dto.courseIds.Distinct().ToList();
            var existingCourseIds = await db.Courses.Where(c => ids.Contains(c.CourseId))
                .Select(c => c.CourseId).ToListAsync();
            if (existingCourseIds.Count != ids.Count)
                return BadRequest(new { message = "One or more courses do not exist." });
            var alreadyEnrolled = await db.StudentCourses.AnyAsync(sc =>
                sc.StudentId == student.StudentId && ids.Contains(sc.CourseId));
            if (alreadyEnrolled)
                return Conflict(new { message = "You are already enrolled in one or more selected courses." });

            db.StudentCourses.AddRange(ids.Select(id => new StudentCourse
            {
                StudentId = student.StudentId,
                CourseId = id,
                SelectedPlanType = plan.Type,
                SelectedDurationWeeks = plan.Weeks,
                SelectedClassesPerWeek = plan.ClassesPerWeek,
                SelectedTotalClasses = 16
            }));
            try
            {
                await db.SaveChangesAsync();
            }
            catch (DbUpdateException)
            {
                // A concurrent enrollment can violate the existing composite key.
                if (await db.StudentCourses.AsNoTracking().AnyAsync(sc =>
                    sc.StudentId == student.StudentId && ids.Contains(sc.CourseId)))
                    return Conflict(new { message = "You are already enrolled in one or more selected courses." });
                throw;
            }
            return Ok(new
            {
                message = "Course enrolled successfully.",
                added = ids.Count,
                plan_type = plan.Type,
                duration_weeks = plan.Weeks,
                classes_per_week = plan.ClassesPerWeek,
                total_classes = 16
            });
        }


        // =====================================================
        // TOP 5 TUTOR RECOMMENDATIONS
        // =====================================================
        // This is a read-only recommendation endpoint. It deliberately does
        // not change Student_Course or create a second enrollment mechanism.
        // Tutor selection continues through the existing create-request flow.
        [Authorize]
        [HttpGet("top-tutors")]
        public async Task<IActionResult> GetTopTutors([FromQuery] int courseId)
        {
            try
            {
                if (courseId <= 0)
                {
                    return BadRequest(new { message = "A valid course is required." });
                }

                var userIdClaim = User.FindFirst(ClaimTypes.NameIdentifier)
                                  ?? User.FindFirst("sub");

                if (!int.TryParse(userIdClaim?.Value, out int userId))
                {
                    return Unauthorized(new { message = "Invalid token." });
                }

                var student = await db.Students
                    .AsNoTracking()
                    .FirstOrDefaultAsync(s => s.UserId == userId);

                if (student == null)
                {
                    return NotFound(new { message = "Student not found." });
                }

                var course = await db.Courses
                    .AsNoTracking()
                    .Where(c => c.CourseId == courseId)
                    .Select(c => new { c.CourseId, c.CourseTitle })
                    .FirstOrDefaultAsync();

                if (course == null)
                {
                    return NotFound(new { message = "Course not found." });
                }

                var enrollment = await db.StudentCourses
                    .AsNoTracking()
                    .FirstOrDefaultAsync(sc =>
                        sc.StudentId == student.StudentId &&
                        sc.CourseId == courseId);

                // A Tutor_Course row is the existing record that says a tutor
                // teaches the selected course. Approved is the current admin
                // status; Active is retained for existing/seeded records.
                // Rejected course verification is not eligible. Pending stays
                // visible for compatibility with the existing tutor search.
                var eligibleTutors = await
                (
                    from tc in db.TutorCourses.AsNoTracking()
                    join t in db.Tutors.AsNoTracking()
                        on tc.TutorId equals t.TutorId
                    join u in db.Users.AsNoTracking()
                        on t.UserId equals u.UserId
                    where
                        tc.CourseId == courseId &&
                        (t.Status == "Approved" || t.Status == "Active") &&
                        (t.TeachingMode == "Visiting" ||
                         t.TeachingMode == "Non-Visiting") &&
                        u.AccountStatus == "Active" &&
                        tc.GradeVerificationStatus != "Rejected"
                    select new
                    {
                        TutorId = t.TutorId,
                        TutorName = u.FullName,
                        Qualification = t.Qualification,
                        Experience = t.Experience,
                        TeachingMode = t.TeachingMode,
                        Location = t.Location,
                        Institute = tc.Institute,
                        Grade = tc.Grade,
                        LabCompleted = tc.LabCompleted,
                        VerificationStatus = tc.GradeVerificationStatus
                    }
                ).ToListAsync();

                var eligibleTutorIds = eligibleTutors
                    .Select(x => x.TutorId)
                    .ToList();

                // Use actual student feedback for this course only. This matches
                // the rating scope used by the existing tutor search endpoints.
                // Null ratings and feedback not marked as Student are excluded.
                var ratings = await db.Feedbacks
                    .AsNoTracking()
                    .Where(f =>
                        f.CourseId == courseId &&
                        f.FeedbackBy == "Student" &&
                        f.StudentId != null &&
                        f.TutorId != null &&
                        f.Rating != null &&
                        eligibleTutorIds.Contains(f.TutorId.GetValueOrDefault()))
                    .GroupBy(f => f.TutorId.GetValueOrDefault())
                    .Select(g => new
                    {
                        TutorId = g.Key,
                        AverageRating = g.Average(x => x.Rating),
                        TotalFeedback = g.Count()
                    })
                    .ToListAsync();

                var ratingsLookup = ratings.ToDictionary(x => x.TutorId);

                // Do not round before ordering: the unrounded database average
                // determines rank. Ties use feedback count and then stable
                // name/id ordering so the result is deterministic.
                var rankedTutors = eligibleTutors
                    .Select(x =>
                    {
                        ratingsLookup.TryGetValue(x.TutorId, out var rating);

                        return new
                        {
                            x.TutorId,
                            x.TutorName,
                            x.Qualification,
                            x.Experience,
                            x.TeachingMode,
                            x.Location,
                            x.Institute,
                            x.Grade,
                            x.LabCompleted,
                            x.VerificationStatus,
                            AverageRating = rating == null
                                ? 0d
                                : rating.AverageRating ?? 0d,
                            TotalFeedback = rating?.TotalFeedback ?? 0
                        };
                    })
                    .OrderByDescending(x => x.AverageRating)
                    .ThenByDescending(x => x.TotalFeedback)
                    .ThenBy(x => x.TutorName ?? string.Empty)
                    .ThenBy(x => x.TutorId)
                    .Take(5)
                    .ToList();

                var topTutorIds = rankedTutors
                    .Select(x => x.TutorId)
                    .ToList();

                // Load profile-only relations for just the five returned tutors,
                // rather than adding a second profile controller or service.
                var previousTeachers = await db.TutorPreviousTeachers
                    .AsNoTracking()
                    .Where(x =>
                        topTutorIds.Contains(x.TutorId) &&
                        (x.CourseId == courseId || x.CourseId == null))
                    .Select(x => new
                    {
                        TutorId = x.TutorId,
                        PreviousTeacherId = x.PreviousTeacherId,
                        TeacherName = x.TeacherName,
                        Institute = x.Institute,
                        CourseId = x.CourseId,
                        StudyYear = x.StudyYear,
                        Description = x.Description
                    })
                    .ToListAsync();

                var programmingLanguages = await
                (
                    from tpl in db.TutorCourseProgrammingLanguages.AsNoTracking()
                    join pl in db.ProgrammingLanguages.AsNoTracking()
                        on tpl.LanguageId equals pl.LanguageId
                    where
                        topTutorIds.Contains(tpl.TutorId) &&
                        tpl.CourseId == courseId &&
                        pl.Status == true
                    select new
                    {
                        TutorId = tpl.TutorId,
                        LanguageId = pl.LanguageId,
                        LanguageName = pl.LanguageName
                    }
                ).ToListAsync();

                return Ok(new
                {
                    success = true,
                    course_id = course.CourseId,
                    course_name = course.CourseTitle,
                    is_enrolled = enrollment != null,
                    rating_scope = "selected_course",
                    total_eligible_tutors = eligibleTutors.Count,
                    rated_eligible_tutors = ratings.Count,
                    total_returned = rankedTutors.Count,
                    tutors = rankedTutors.Select((x, index) => new
                    {
                        rank = index + 1,
                        tutor_id = x.TutorId,
                        tutor_name = x.TutorName,

                        // The current Users table has no profile-picture
                        // column. The React Native screen uses its bundled
                        // avatar fallback when this value is null; no schema
                        // or duplicate profile table is introduced here.
                        profile_picture_url = (string?)null,
                        average_rating = Math.Round(x.AverageRating, 2),
                        total_feedback = x.TotalFeedback,
                        // Keep the existing tutor-search field name as an
                        // alias so other screens can consume this response.
                        total_reviews = x.TotalFeedback,
                        institute = x.Institute,
                        qualification = x.Qualification,
                        experience = x.Experience,
                        teaching_mode = x.TeachingMode,
                        location = x.Location,
                        grade = x.Grade,
                        lab_completed = x.LabCompleted,
                        course_verification_status = x.VerificationStatus,
                        previous_teachers = previousTeachers
                            .Where(p => p.TutorId == x.TutorId)
                            .Select(p => new
                            {
                                previous_teacher_id = p.PreviousTeacherId,
                                teacher_name = p.TeacherName,
                                institute = p.Institute,
                                course_id = p.CourseId,
                                study_year = p.StudyYear,
                                description = p.Description
                            })
                            .ToList(),
                        programming_languages = programmingLanguages
                            .Where(p => p.TutorId == x.TutorId)
                            .Select(p => new
                            {
                                language_id = p.LanguageId,
                                language_name = p.LanguageName
                            })
                            .ToList()
                    }).ToList()
                });
            }
            catch (Exception ex)
            {
                Console.WriteLine("TOP TUTORS ERROR: " + ex.ToString());

                return StatusCode(500, new
                {
                    success = false,
                    message = "Unable to load top tutor recommendations.",
                    error = ex.Message
                });
            }
        }

        [Authorize]
        [HttpGet("search-by-time-location-visiting-tutor")]
        public async Task<IActionResult> SearchTutorByTimeAndLocation(double? userLat = null, double? userLng = null, int courseId = 0, string sortBy = "feedback")
        {
            try
            {
                // =====================================================
                // STEP 0: VERIFY STUDENT
                // =====================================================

                var userIdClaim = User.FindFirst(
                    System.Security.Claims.ClaimTypes.NameIdentifier);

                if (userIdClaim == null ||
                    !int.TryParse(userIdClaim.Value, out int userId))
                {
                    return Unauthorized(new { message = "Invalid token or user ID." });
                }

                var student = await db.Students
                    .FirstOrDefaultAsync(s => s.UserId == userId);

                if (student == null)
                {
                    return Unauthorized(new { message = "Student account not found." });
                }

                int studentId = student.StudentId;

                // =====================================================
                // STEP 1: VALIDATE COURSE
                // =====================================================

                var courseExists = await db.Courses
                    .AnyAsync(c => c.CourseId == courseId);

                if (!courseExists)
                {
                    return NotFound(new { message = "Course not found." });
                }

                // =====================================================
                // STEP 1.5: LOAD STUDENT'S ENROLLED COURSE PLAN
                //
                // The plan saved at enrollment decides how many common
                // weekly slots a tutor must share with the student
                // before the tutor is shown in the results:
                //
                //   1   -> Normal       16 weeks x 1 class/week -> 1 slot
                //   2   -> Accelerated   8 weeks x 2 classes/week -> 2 slots
                //   4   -> Accelerated   4 weeks x 4 classes/week -> 4 slots
                // =====================================================

                var enrollment = await db.StudentCourses
                    .AsNoTracking()
                    .FirstOrDefaultAsync(sc =>
                        sc.StudentId == studentId &&
                        sc.CourseId == courseId);

                int requiredSlotsPerWeek =
                    enrollment?.SelectedClassesPerWeek ?? 1;

                if (requiredSlotsPerWeek < 1)
                {
                    requiredSlotsPerWeek = 1;
                }

                string enrolledPlanType =
                    enrollment?.SelectedPlanType ?? "Normal";

                // =====================================================
                // STEP 2: NORMALIZE SORT
                // =====================================================

                sortBy = (sortBy ?? "feedback").Trim().ToLower();

                var validSortOptions = new[]
                {
                    "institute", "feedback", "grade", "fee"
                };

                if (!validSortOptions.Contains(sortBy))
                {
                    sortBy = "feedback";
                }

                // =====================================================
                // STEP 3: VALIDATE LOCATION
                // =====================================================

                if (userLat.HasValue != userLng.HasValue)
                {
                    return BadRequest(new { message = "Invalid student location." });
                }

                double? effectiveLat = userLat ?? student.Latitude;
                double? effectiveLng = userLng ?? student.Longitude;

                if (!effectiveLat.HasValue || !effectiveLng.HasValue)
                {
                    return BadRequest(new
                    {
                        message = "Student location is not available. Please update your location."
                    });
                }

                if (!TravelTimeService.IsValidCoordinate(effectiveLat, effectiveLng))
                {
                    return BadRequest(new { message = "Invalid student location." });
                }

                double resolvedStudentLat = effectiveLat.Value;
                double resolvedStudentLng = effectiveLng.Value;

                // =====================================================
                // STEP 4: LOAD STUDENT SCHEDULES
                // =====================================================

                var studentSchedules = await db.StudentSchedules
                    .Where(x => x.StudentId == studentId)
                    .ToListAsync();

                if (studentSchedules.Count == 0)
                {
                    return NotFound(new
                    {
                        message = "Student has no schedules defined."
                    });
                }

                // =====================================================
                // STEP 5: LOAD ACCEPTED REQUESTS
                // =====================================================

                var acceptedRequests = await db.Requests
                    .Where(r => r.Status == "Accepted")
                    .Select(r => new
                    {
                        r.TutorId,
                        r.Day,
                        r.Time,
                        r.RequestType,
                        r.ClassDate
                    })
                    .ToListAsync();

                // =====================================================
                // STEP 6: LOAD VISITING TUTOR SCHEDULES
                // =====================================================

                var allTutorSchedules =
                    await
                    (
                        from sch in db.Schedules

                        join t in db.Tutors
                            on sch.TutorId equals t.TutorId

                        join u in db.Users
                            on t.UserId equals u.UserId

                        join tc in db.TutorCourses
                            on new
                            {
                                TutorId = t.TutorId,
                                CourseId = courseId
                            }
                            equals new
                            {
                                TutorId = tc.TutorId,
                                CourseId = tc.CourseId
                            }

                        join tcr in db.TutorCourseRates
                            on new
                            {
                                TutorId = t.TutorId,
                                CourseId = courseId
                            }
                            equals new
                            {
                                TutorId = tcr.TutorId,
                                CourseId = tcr.CourseId
                            }

                        where
                            tc.CourseId == courseId &&
                            t.TeachingMode == "Visiting" &&
                            (t.Status == "Approved" || t.Status == "Active") &&
                            u.AccountStatus == "Active"

                        select new
                        {
                            TutorId = t.TutorId,
                            Tutor = t,
                            User = u,

                            Institute = tc.Institute,
                            Grade = tc.Grade,

                            // NEW: LAB INFORMATION
                            LabCompleted = tc.LabCompleted,

                            HourlyRate = tcr.HourlyRate,

                            SlotDay = sch.Day,
                            SlotTime = sch.Time
                        }
                    )
                    .ToListAsync();

                Console.WriteLine(
                    $"TOTAL VISITING TUTOR SLOTS: {allTutorSchedules.Count}");

                // =====================================================
                // STEP 6.1: LOAD PREVIOUS TEACHERS
                // =====================================================
                // Course-specific previous teachers + general teachers.
                // General teachers have CourseId = NULL.
                // =====================================================

                var previousTeachers = await db.TutorPreviousTeachers
                    .Where(x =>
                        x.CourseId == courseId ||
                        x.CourseId == null)
                    .Select(x => new
                    {
                        x.TutorId,
                        previous_teacher_id = x.PreviousTeacherId,
                        teacher_name = x.TeacherName,
                        institute = x.Institute,
                        course_id = x.CourseId,
                        study_year = x.StudyYear,
                        description = x.Description
                    })
                    .ToListAsync();

                var previousTeachersLookup = previousTeachers
                    .GroupBy(x => x.TutorId)
                    .ToDictionary(
                        g => g.Key,
                        g => g.Select(x => new
                        {
                            x.previous_teacher_id,
                            x.teacher_name,
                            x.institute,
                            x.course_id,
                            x.study_year,
                            x.description
                        }).ToList());

                // =====================================================
                // STEP 6.2: LOAD PROGRAMMING LANGUAGES
                // =====================================================
                // Get languages only for the selected course.
                // =====================================================

                var programmingLanguages =
                    await
                    (
                        from tpl in db.TutorCourseProgrammingLanguages

                        join pl in db.ProgrammingLanguages
                            on tpl.LanguageId equals pl.LanguageId

                        where
                            tpl.CourseId == courseId &&
                            pl.Status == true

                        select new
                        {
                            tpl.TutorId,
                            language_id = pl.LanguageId,
                            language_name = pl.LanguageName
                        }
                    )
                    .ToListAsync();

                var programmingLanguagesLookup = programmingLanguages
                    .GroupBy(x => x.TutorId)
                    .ToDictionary(
                        g => g.Key,
                        g => g.Select(x => new
                        {
                            x.language_id,
                            x.language_name
                        }).ToList());

                // =====================================================
                // STEP 7: FIND COMMON SLOTS
                // =====================================================

                var tutorsWithCommonSlots = allTutorSchedules
                    .GroupBy(x => x.TutorId)
                    .Select(g =>
                    {
                        var tutorSlots = g.ToList();

                        var commonSlots = new List<TutorAvailableSlotDto>();

                        foreach (var ts in tutorSlots)
                        {
                            foreach (var ss in studentSchedules)
                            {
                                if (NormalizeDay(ts.SlotDay) !=
                                    NormalizeDay(ss.Day))
                                {
                                    continue;
                                }

                                if (NormalizeTime(ts.SlotTime) !=
                                    NormalizeTime(ss.Time))
                                {
                                    continue;
                                }

                                // -------------------------------------
                                // PARSE TUTOR TIME
                                // -------------------------------------

                                if (!TryParseTimeRange(
                                    ts.SlotTime,
                                    out TimeSpan tutorStartTime,
                                    out TimeSpan tutorEndTime))
                                {
                                    var exactRequest = acceptedRequests.FirstOrDefault(r =>
                                        r.TutorId == ts.TutorId &&
                                        NormalizeDay(r.Day) == NormalizeDay(ts.SlotDay) &&
                                        NormalizeTime(r.Time) == NormalizeTime(ts.SlotTime));

                                    if (exactRequest != null &&
                                        string.Equals(
                                            exactRequest.RequestType,
                                            "Normal",
                                            StringComparison.OrdinalIgnoreCase))
                                    {
                                        continue;
                                    }

                                    if (exactRequest != null)
                                    {
                                        commonSlots.Add(new TutorAvailableSlotDto
                                        {
                                            day = ts.SlotDay,
                                            time = ts.SlotTime,
                                            is_available = false,
                                            availability_message =
                                                $"Not Available on this {exactRequest.Day}. Available onward.",
                                            request_type = exactRequest.RequestType,
                                            class_date = exactRequest.ClassDate
                                        });
                                    }

                                    continue;
                                }

                                // -------------------------------------
                                // CHECK ACCEPTED REQUEST OVERLAP
                                // -------------------------------------

                                var request = acceptedRequests.FirstOrDefault(r =>
                                    r.TutorId == ts.TutorId &&
                                    NormalizeDay(r.Day) == NormalizeDay(ts.SlotDay) &&
                                    (
                                        (
                                            TryParseTimeRange(
                                                r.Time,
                                                out TimeSpan requestStartTime,
                                                out TimeSpan requestEndTime)
                                            &&
                                            IsTimeOverlapping(
                                                tutorStartTime,
                                                tutorEndTime,
                                                TimeOnly.FromTimeSpan(requestStartTime),
                                                TimeOnly.FromTimeSpan(requestEndTime))
                                        )
                                        ||
                                        (
                                            !TryParseTimeRange(r.Time, out _, out _) &&
                                            NormalizeTime(r.Time) == NormalizeTime(ts.SlotTime)
                                        )
                                    ));

                                if (request == null)
                                {
                                    commonSlots.Add(new TutorAvailableSlotDto
                                    {
                                        day = ts.SlotDay,
                                        time = ts.SlotTime,
                                        is_available = true,
                                        availability_message = "Available",
                                        request_type = "",
                                        class_date = null
                                    });

                                    continue;
                                }

                                // NORMAL CLASS BLOCKS THE SLOT
                                if (string.Equals(
                                    request.RequestType,
                                    "Normal",
                                    StringComparison.OrdinalIgnoreCase))
                                {
                                    continue;
                                }

                                // RESCHEDULE / PRESCHEDULE
                                commonSlots.Add(new TutorAvailableSlotDto
                                {
                                    day = ts.SlotDay,
                                    time = ts.SlotTime,
                                    is_available = false,
                                    availability_message =
                                        $"Not Available on this {request.Day}. Available onward.",
                                    request_type = request.RequestType,
                                    class_date = request.ClassDate
                                });
                            }
                        }

                        // REMOVE DUPLICATE SLOTS

                        commonSlots = commonSlots
                            .GroupBy(x => new { x.day, x.time })
                            .Select(x => x.First())
                            .ToList();

                        var first = tutorSlots.First();

                        return new
                        {
                            TutorId = g.Key,
                            Tutor = first.Tutor,
                            User = first.User,

                            Institute = first.Institute,
                            Grade = first.Grade,
                            LabCompleted = first.LabCompleted,

                            HourlyRate = first.HourlyRate,

                            CommonSlots = commonSlots
                        };
                    })
                    // PLAN FILTER: a tutor is only shown when they share
                    // at least the number of AVAILABLE common weekly slots
                    // required by the student's enrolled course plan
                    // (1 slot for Normal, 2 for Fast track 8x2,
                    //  4 for Fast track 4x4).
                    .Where(x =>
                        x.CommonSlots.Count(s => s.is_available) >=
                        requiredSlotsPerWeek)
                    .ToList();

                // =====================================================
                // STEP 8: GET FEEDBACK / RATINGS
                // =====================================================

                var tutorRatings = await db.Feedbacks
                    .Where(f =>
                        f.FeedbackBy == "Student" &&
                        f.CourseId == courseId)
                    .GroupBy(f => f.TutorId)
                    .Select(g => new
                    {
                        TutorId = g.Key,
                        AverageRating = g.Average(x => x.Rating),
                        TotalReviews = g.Count()
                    })
                    .ToListAsync();

                var ratingsLookup = tutorRatings.ToDictionary(r => r.TutorId);

                // =====================================================
                // STEP 9: BUILD RESULT & CALCULATE REAL ROAD TRAVEL TIME
                // =====================================================

                var eligibleTutors = tutorsWithCommonSlots
                    .Select(x =>
                    {
                        bool hasValidLocation = TravelTimeService.IsValidCoordinate(
                            x.Tutor.Latitude,
                            x.Tutor.Longitude);

                        double tutorRadius = (double)(x.Tutor.Radius ?? 0);
                        double? straightLineKm = null;

                        if (hasValidLocation)
                        {
                            straightLineKm = CalculateDistance(
                                resolvedStudentLat,
                                resolvedStudentLng,
                                x.Tutor.Latitude!.Value,
                                x.Tutor.Longitude!.Value);
                        }

                        return new
                        {
                            Item = x,
                            HasValidLocation = hasValidLocation,
                            TutorRadius = tutorRadius,
                            StraightLineKm = straightLineKm
                        };
                    })
                    // Keep tutors with valid coordinates within the tutor's service radius,
                    // and retain tutors missing coordinates so the UI can show "location unavailable".
                    .Where(e => !e.HasValidLocation || (e.StraightLineKm.HasValue && e.StraightLineKm.Value <= e.TutorRadius))
                    .ToList();

                var travelDestinations = eligibleTutors
                    .Where(e => e.HasValidLocation)
                    .Select(e => new TravelDestination(
                        e.Item.TutorId,
                        e.Item.Tutor.Latitude!.Value,
                        e.Item.Tutor.Longitude!.Value))
                    .ToList();

                var travelEstimates = await _travelTimeService.GetDrivingTravelEstimatesAsync(
                    resolvedStudentLat,
                    resolvedStudentLng,
                    travelDestinations,
                    HttpContext?.RequestAborted ?? CancellationToken.None);

                var result = eligibleTutors
                    .Select(e =>
                    {
                        var x = e.Item;

                        double? distanceKm = null;
                        int? travelTimeMinutes = null;
                        string travelStatus;
                        string? travelMessage;

                        if (!e.HasValidLocation)
                        {
                            travelStatus = "location_unavailable";
                            travelMessage = "Tutor location is unavailable.";
                        }
                        else if (travelEstimates.TryGetValue(x.TutorId, out var estimate))
                        {
                            travelStatus = estimate.Status;
                            travelMessage = estimate.Message;

                            if (estimate.DistanceKm.HasValue || estimate.TravelTimeMinutes.HasValue)
                            {
                                distanceKm = estimate.DistanceKm;
                                travelTimeMinutes = estimate.TravelTimeMinutes;
                            }
                        }
                        else
                        {
                            travelStatus = "routing_error";
                            travelMessage = "Unable to calculate road travel time right now.";
                        }

                        // RATINGS

                        ratingsLookup.TryGetValue(
                            x.TutorId,
                            out var ratingInfo);

                        double averageRating =
                            ratingInfo != null
                                ? Math.Round((double)ratingInfo.AverageRating, 1)
                                : 0;

                        int totalReviews =
                            ratingInfo?.TotalReviews ?? 0;

                        // PREVIOUS TEACHERS

                        object tutorPreviousTeachers =
                            previousTeachersLookup.TryGetValue(
                                x.TutorId,
                                out var teachers)
                                ? (object)teachers
                                : new List<object>();

                        // PROGRAMMING LANGUAGES

                        object tutorProgrammingLanguages =
                            programmingLanguagesLookup.TryGetValue(
                                x.TutorId,
                                out var languages)
                                ? (object)languages
                                : new List<object>();

                        return new
                        {
                            tutor_id = x.TutorId,
                            tutor_name = x.User.FullName,
                            location = string.IsNullOrWhiteSpace(x.Tutor.Location)
                                ? (e.HasValidLocation ? null : "Location unavailable")
                                : x.Tutor.Location,
                            latitude = e.HasValidLocation ? x.Tutor.Latitude : (double?)null,
                            longitude = e.HasValidLocation ? x.Tutor.Longitude : (double?)null,
                            is_location_available = e.HasValidLocation,

                            distance = distanceKm,
                            distance_km = distanceKm,
                            straight_line_distance_km = e.StraightLineKm.HasValue
                                ? Math.Round(e.StraightLineKm.Value, 2)
                                : (double?)null,
                            travel_time_minutes = travelTimeMinutes,
                            travel_mode = "driving",
                            travel_status = travelStatus,
                            travel_message = travelMessage,
                            tutor_radius = e.TutorRadius,

                            institute = x.Institute,
                            grade = x.Grade,

                            // NEW FIELDS
                            lab_completed = x.LabCompleted,
                            previous_teachers = (object)tutorPreviousTeachers,
                            programming_languages = (object)tutorProgrammingLanguages,

                            hourly_rate = x.HourlyRate,
                            // Existing Tutor table columns; no schema change required.
                            qualification = x.Tutor.Qualification,
                            experience = x.Tutor.Experience,

                            average_rating = averageRating,
                            total_reviews = totalReviews,

                            common_slots = x.CommonSlots
                        };
                    })
                    .ToList();

                // =====================================================
                // STEP 10: SORT
                // =====================================================

                switch (sortBy)
                {
                    case "institute":
                        result = result
                            .OrderBy(x => x.institute ?? "")
                            .ThenByDescending(x => x.average_rating)
                            .ThenBy(x => x.distance ?? x.straight_line_distance_km ?? double.MaxValue)
                            .ToList();
                        break;

                    case "feedback":
                        result = result
                            .OrderByDescending(x => x.average_rating)
                            .ThenByDescending(x => x.total_reviews)
                            .ThenBy(x => x.distance ?? x.straight_line_distance_km ?? double.MaxValue)
                            .ToList();
                        break;

                    case "grade":
                        result = result
                            .OrderBy(x => GetGradeOrder(x.grade))
                            .ThenByDescending(x => x.average_rating)
                            .ThenBy(x => x.distance ?? x.straight_line_distance_km ?? double.MaxValue)
                            .ToList();
                        break;

                    case "fee":
                        result = result
                            .OrderBy(x => x.hourly_rate)
                            .ThenByDescending(x => x.average_rating)
                            .ThenBy(x => x.distance ?? x.straight_line_distance_km ?? double.MaxValue)
                            .ToList();
                        break;

                    default:
                        result = result
                            .OrderByDescending(x => x.average_rating)
                            .ThenByDescending(x => x.total_reviews)
                            .ThenBy(x => x.distance ?? x.straight_line_distance_km ?? double.MaxValue)
                            .ToList();
                        break;
                }

                // =====================================================
                // STEP 11: NO RESULT
                // =====================================================

                if (result.Count == 0)
                {
                    return NotFound(new
                    {
                        message =
                            "No approved Visiting tutors available in your area for this course."
                    });
                }

                // =====================================================
                // STEP 12: FINAL RESPONSE
                // =====================================================

                return Ok(new
                {
                    sort_by = sortBy,
                    course_id = courseId,
                    teaching_mode = "Visiting",
                    plan_type = enrolledPlanType,
                    required_slots_per_week = requiredSlotsPerWeek,
                    student_location = new
                    {
                        location = student.Location,
                        latitude = resolvedStudentLat,
                        longitude = resolvedStudentLng
                    },
                    total_tutors = result.Count,
                    tutors = result
                });
            }
            catch (Exception ex)
            {
                Console.WriteLine(
                    "SEARCH VISITING TUTOR ERROR: " + ex.ToString());

                return StatusCode(500, new
                {
                    message =
                        "An error occurred while searching Visiting tutors.",
                    error = ex.Message
                });
            }
        }

        // =============================================================
        // COMPARE TUTORS  (Compare Tutors feature)
        // -------------------------------------------------------------
        // Returns the real tutor details needed by the Flutter
        // "Compare Tutors" screen for 2 or 3 tutors of the SAME course,
        // so a student can review them side by side before selecting.
        //
        // Existing tables / columns only - no schema change:
        //   Tutor        : tutor_id, qualification, experience, location,
        //                  latitude, longitude, radius, teaching_mode, status
        //   Users        : full_name, account_status
        //   Tutor_Course : institute, grade, lab_completed
        //   Tutor_Course_Rate : hourly_rate
        //   Feedback     : rating -> average_rating / total_reviews
        // =============================================================

        [Authorize]
        [HttpGet("compare-tutors")]
        public async Task<IActionResult> CompareTutors([FromQuery] int courseId, [FromQuery] string? tutorIds = null)
        {
            try
            {
                const int MinCompare = 2;
                const int MaxCompare = 3;

                // ---------- STEP 1: VERIFY STUDENT ----------

                var userIdClaim = User.FindFirst(ClaimTypes.NameIdentifier);

                if (userIdClaim == null ||
                    !int.TryParse(userIdClaim.Value, out int userId))
                {
                    return Unauthorized(new { message = "Invalid token or user ID." });
                }

                var student = await db.Students
                    .AsNoTracking()
                    .FirstOrDefaultAsync(s => s.UserId == userId);

                if (student == null)
                {
                    return Unauthorized(new { message = "Student account not found." });
                }

                // ---------- STEP 2: VALIDATE COURSE ----------

                if (courseId <= 0)
                {
                    return BadRequest(new { message = "A valid course is required." });
                }

                var course = await db.Courses
                    .AsNoTracking()
                    .Where(c => c.CourseId == courseId)
                    .Select(c => new
                    {
                        c.CourseId,
                        c.CourseTitle,
                        c.HasLabComponent
                    })
                    .FirstOrDefaultAsync();

                if (course == null)
                {
                    return NotFound(new { message = "Course not found." });
                }

                // ---------- STEP 3: READ THE SELECTED TUTOR IDS ----------
                // Accepts "3,7,9" (comma / semicolon / pipe / space separated).

                var selectedIds = new List<int>();

                if (!string.IsNullOrWhiteSpace(tutorIds))
                {
                    foreach (var part in tutorIds.Split(
                        new[] { ',', ';', '|', ' ' },
                        StringSplitOptions.RemoveEmptyEntries))
                    {
                        if (int.TryParse(part.Trim(), out int parsedId) &&
                            parsedId > 0 &&
                            !selectedIds.Contains(parsedId))
                        {
                            selectedIds.Add(parsedId);
                        }
                    }
                }

                if (selectedIds.Count < MinCompare)
                {
                    return BadRequest(new
                    {
                        message = "Select at least 2 tutors to compare.",
                        minimum = MinCompare,
                        selected = selectedIds.Count
                    });
                }

                if (selectedIds.Count > MaxCompare)
                {
                    return BadRequest(new
                    {
                        message = "You can compare a maximum of 3 tutors.",
                        maximum = MaxCompare,
                        selected = selectedIds.Count
                    });
                }

                // ---------- STEP 4: TUTOR DETAILS FOR THIS COURSE ----------

                var tutorRows = await
                (
                    from t in db.Tutors.AsNoTracking()

                    join u in db.Users.AsNoTracking()
                        on t.UserId equals u.UserId

                    join tc in db.TutorCourses.AsNoTracking()
                        on t.TutorId equals tc.TutorId

                    join rate in db.TutorCourseRates.AsNoTracking()
                        on new { t.TutorId, CourseId = courseId }
                        equals new { rate.TutorId, rate.CourseId }
                        into rates

                    from rate in rates.DefaultIfEmpty()

                    where
                        selectedIds.Contains(t.TutorId) &&
                        tc.CourseId == courseId &&
                        tc.GradeVerificationStatus != "Rejected" &&
                        (t.Status == "Approved" || t.Status == "Active") &&
                        u.AccountStatus == "Active"

                    select new
                    {
                        TutorId = t.TutorId,
                        TutorName = u.FullName,
                        Qualification = t.Qualification,
                        Experience = t.Experience,
                        TeachingMode = t.TeachingMode,
                        TutorStatus = t.Status,
                        Location = t.Location,
                        Latitude = t.Latitude,
                        Longitude = t.Longitude,
                        Radius = t.Radius,

                        Institute = tc.Institute,
                        Grade = tc.Grade,
                        LabCompleted = tc.LabCompleted,
                        GradeVerificationStatus = tc.GradeVerificationStatus,

                        HourlyRate = rate == null
                            ? (decimal?)null
                            : rate.HourlyRate
                    }
                ).ToListAsync();

                // One row per tutor (a tutor can have more than one rate row).
                var tutors = tutorRows
                    .GroupBy(x => x.TutorId)
                    .Select(g => g.First())
                    .ToList();

                if (tutors.Count < MinCompare)
                {
                    return NotFound(new
                    {
                        message = "The selected tutors are not available for this course.",
                        found = tutors.Count,
                        minimum = MinCompare
                    });
                }

                var tutorIdList = tutors.Select(x => x.TutorId).ToList();

                // ---------- STEP 5: RATINGS / REVIEWS ----------

                var ratings = await db.Feedbacks
                    .AsNoTracking()
                    .Where(f =>
                        f.FeedbackBy == "Student" &&
                        f.CourseId == courseId &&
                        f.Rating.HasValue &&
                        f.TutorId.HasValue &&
                        tutorIdList.Contains(f.TutorId.Value))
                    .GroupBy(f => f.TutorId)
                    .Select(g => new
                    {
                        TutorId = g.Key,
                        // AVG over the nullable column; null ratings are
                        // already filtered out above.
                        AverageRating = g.Average(x => x.Rating),
                        TotalReviews = g.Count()
                    })
                    .ToListAsync();

                var ratingsLookup = ratings
                    .Where(r => r.TutorId.HasValue)
                    .ToDictionary(r => r.TutorId!.Value);

                // ---------- STEP 6: DISTANCE (existing TravelTimeService) ----------

                double? studentLat = student.Latitude;
                double? studentLng = student.Longitude;

                bool hasStudentLocation =
                    studentLat.HasValue &&
                    studentLng.HasValue &&
                    TravelTimeService.IsValidCoordinate(studentLat, studentLng);

                var destinations = new List<TravelDestination>();

                if (hasStudentLocation)
                {
                    foreach (var t in tutors)
                    {
                        if (TravelTimeService.IsValidCoordinate(t.Latitude, t.Longitude))
                        {
                            destinations.Add(new TravelDestination(
                                t.TutorId,
                                t.Latitude!.Value,
                                t.Longitude!.Value));
                        }
                    }
                }

                var travelEstimates = new Dictionary<int, TravelEstimateResult>();

                if (hasStudentLocation && destinations.Count > 0)
                {
                    try
                    {
                        travelEstimates =
                            await _travelTimeService.GetDrivingTravelEstimatesAsync(
                                studentLat!.Value,
                                studentLng!.Value,
                                destinations,
                                HttpContext?.RequestAborted ?? CancellationToken.None);
                    }
                    catch
                    {
                        // Travel time is optional for comparison - never fail
                        // the screen because the routing provider is down.
                        travelEstimates = new Dictionary<int, TravelEstimateResult>();
                    }
                }

                // ---------- STEP 7: BUILD THE COMPARISON PAYLOAD ----------

                var result = tutors
                    .Select(t =>
                    {
                        bool hasTutorLocation = TravelTimeService.IsValidCoordinate(
                            t.Latitude,
                            t.Longitude);

                        double? distanceKm = null;
                        int? travelTimeMinutes = null;
                        double? straightLineKm = null;
                        string travelStatus;
                        string travelMessage;

                        if (!hasTutorLocation)
                        {
                            travelStatus = "location_unavailable";
                            travelMessage = "Tutor location is unavailable.";
                        }
                        else if (!hasStudentLocation)
                        {
                            travelStatus = "location_unavailable";
                            travelMessage = "Your location is not available.";
                        }
                        else
                        {
                            straightLineKm = Math.Round(
                                CalculateDistance(
                                    studentLat!.Value,
                                    studentLng!.Value,
                                    t.Latitude!.Value,
                                    t.Longitude!.Value),
                                2);

                            if (travelEstimates.TryGetValue(t.TutorId, out var estimate))
                            {
                                travelStatus = estimate.Status;
                                travelMessage = estimate.Message ?? string.Empty;

                                if (estimate.DistanceKm.HasValue || estimate.TravelTimeMinutes.HasValue)
                                {
                                    distanceKm = estimate.DistanceKm;
                                    travelTimeMinutes = estimate.TravelTimeMinutes;
                                }
                            }
                            else
                            {
                                travelStatus = "routing_error";
                                travelMessage = "Unable to calculate road travel time right now.";
                            }
                        }

                        ratingsLookup.TryGetValue(t.TutorId, out var ratingInfo);

                        double averageRating = Math.Round(
                            ratingInfo?.AverageRating ?? 0,
                            1);

                        int totalReviews = ratingInfo?.TotalReviews ?? 0;

                        return new
                        {
                            tutor_id = t.TutorId,
                            tutor_name = t.TutorName,

                            // The schema has no profile-picture column, so the
                            // app keeps drawing its existing initials avatar.
                            profile_picture_url = (string?)null,

                            qualification = t.Qualification,
                            experience = t.Experience,
                            hourly_rate = t.HourlyRate,
                            teaching_mode = t.TeachingMode,
                            tutor_status = t.TutorStatus,

                            institute = t.Institute,
                            grade = t.Grade,
                            lab_completed = t.LabCompleted,
                            grade_verification_status = t.GradeVerificationStatus,

                            location = string.IsNullOrWhiteSpace(t.Location)
                                ? (hasTutorLocation ? (string?)null : "Location unavailable")
                                : t.Location,

                            latitude = hasTutorLocation ? t.Latitude : (double?)null,
                            longitude = hasTutorLocation ? t.Longitude : (double?)null,
                            is_location_available = hasTutorLocation,
                            tutor_radius = t.Radius,

                            distance_km = distanceKm,
                            straight_line_distance_km = straightLineKm,
                            travel_time_minutes = travelTimeMinutes,
                            travel_mode = "driving",
                            travel_status = travelStatus,
                            travel_message = travelMessage,

                            average_rating = averageRating,
                            total_reviews = totalReviews
                        };
                    })
                    .OrderBy(x => selectedIds.IndexOf(x.tutor_id))
                    .ToList();

                var foundIds = result.Select(x => x.tutor_id).ToList();

                var missingIds = selectedIds
                    .Where(id => !foundIds.Contains(id))
                    .ToList();

                // ---------- STEP 8: RESPONSE ----------

                return Ok(new
                {
                    course_id = course.CourseId,
                    course_title = course.CourseTitle,
                    has_lab_component = course.HasLabComponent,

                    minimum_required = MinCompare,
                    maximum_allowed = MaxCompare,
                    total_tutors = result.Count,
                    missing_tutor_ids = missingIds,

                    student_location_available = hasStudentLocation,
                    student_location = new
                    {
                        location = student.Location,
                        latitude = studentLat,
                        longitude = studentLng
                    },

                    tutors = result
                });
            }
            catch (Exception ex)
            {
                Console.WriteLine("COMPARE TUTORS ERROR: " + ex.ToString());

                return StatusCode(500, new
                {
                    message = "An error occurred while comparing tutors.",
                    error = ex.Message
                });
            }
        }

        // =============================================================
        // TUTOR PROFILE  (used by "View Profile" on the Compare screen)
        // -------------------------------------------------------------
        // Read-only detail view built from existing tables:
        // Tutor, Users, Tutor_Course, Tutor_Course_Rate, Feedback,
        // Tutor_Previous_Teacher, Tutor_Course_Programming_Language.
        // =============================================================

        [Authorize]
        [HttpGet("tutor-profile/{tutorId:int}")]
        public async Task<IActionResult> GetTutorProfile(int tutorId, [FromQuery] int? courseId = null)
        {
            try
            {
                // ---------- STEP 1: VERIFY STUDENT ----------

                var userIdClaim = User.FindFirst(ClaimTypes.NameIdentifier);

                if (userIdClaim == null ||
                    !int.TryParse(userIdClaim.Value, out int userId))
                {
                    return Unauthorized(new { message = "Invalid token or user ID." });
                }

                var student = await db.Students
                    .AsNoTracking()
                    .FirstOrDefaultAsync(s => s.UserId == userId);

                if (student == null)
                {
                    return Unauthorized(new { message = "Student account not found." });
                }

                // ---------- STEP 2: TUTOR ----------

                var tutor = await
                (
                    from t in db.Tutors.AsNoTracking()

                    join u in db.Users.AsNoTracking()
                        on t.UserId equals u.UserId

                    where
                        t.TutorId == tutorId &&
                        (t.Status == "Approved" || t.Status == "Active") &&
                        u.AccountStatus == "Active"

                    select new
                    {
                        t.TutorId,
                        TutorName = u.FullName,
                        t.Qualification,
                        t.Experience,
                        t.TeachingMode,
                        t.Status,
                        t.Location,
                        t.Latitude,
                        t.Longitude,
                        t.Radius
                    }
                ).FirstOrDefaultAsync();

                if (tutor == null)
                {
                    return NotFound(new { message = "Tutor not found." });
                }

                // ---------- STEP 3: COURSES + FEES ----------

                var courses = await
                (
                    from tc in db.TutorCourses.AsNoTracking()

                    join c in db.Courses.AsNoTracking()
                        on tc.CourseId equals c.CourseId

                    join rate in db.TutorCourseRates.AsNoTracking()
                        on new { tc.TutorId, tc.CourseId }
                        equals new { rate.TutorId, rate.CourseId }
                        into rates

                    from rate in rates.DefaultIfEmpty()

                    where
                        tc.TutorId == tutorId &&
                        tc.GradeVerificationStatus != "Rejected"

                    orderby c.CourseTitle

                    select new
                    {
                        course_id = c.CourseId,
                        course_title = c.CourseTitle,
                        hourly_rate = rate == null ? (decimal?)null : rate.HourlyRate,
                        grade = tc.Grade,
                        institute = tc.Institute,
                        is_completed = tc.IsCompleted,
                        completed_date = tc.CompletedDate,
                        lab_completed = tc.LabCompleted,
                        verification_status = tc.GradeVerificationStatus
                    }
                ).ToListAsync();

                // ---------- STEP 4: RATINGS / REVIEWS ----------

                var feedbacks = await db.Feedbacks
                    .AsNoTracking()
                    .Where(f =>
                        f.TutorId == tutorId &&
                        f.FeedbackBy == "Student")
                    .OrderByDescending(f => f.FeedbackDate)
                    .Select(f => new
                    {
                        f.FeedbackId,
                        f.Rating,
                        f.Comment,
                        f.FeedbackDate,
                        f.CourseId
                    })
                    .ToListAsync();

                var ratedFeedbacks = feedbacks
                    .Where(f => f.Rating.HasValue)
                    .ToList();

                double averageRating = ratedFeedbacks.Count > 0
                    ? Math.Round(ratedFeedbacks.Average(f => f.Rating!.Value), 1)
                    : 0;

                int totalReviews = ratedFeedbacks.Count;

                double courseAverageRating = 0;
                int courseTotalReviews = 0;

                if (courseId.HasValue)
                {
                    var scoped = ratedFeedbacks
                        .Where(f => f.CourseId == courseId.Value)
                        .ToList();

                    courseTotalReviews = scoped.Count;

                    courseAverageRating = scoped.Count > 0
                        ? Math.Round(scoped.Average(f => f.Rating!.Value), 1)
                        : 0;
                }

                // ---------- STEP 5: PREVIOUS TEACHERS ----------

                var previousTeachers = await db.TutorPreviousTeachers
                    .AsNoTracking()
                    .Where(x =>
                        x.TutorId == tutorId &&
                        (!courseId.HasValue ||
                         x.CourseId == null ||
                         x.CourseId == courseId.Value))
                    .Select(x => new
                    {
                        previous_teacher_id = x.PreviousTeacherId,
                        teacher_name = x.TeacherName,
                        institute = x.Institute,
                        course_id = x.CourseId,
                        study_year = x.StudyYear,
                        description = x.Description
                    })
                    .ToListAsync();

                // ---------- STEP 6: PROGRAMMING LANGUAGES ----------

                var languages = await
                (
                    from tpl in db.TutorCourseProgrammingLanguages.AsNoTracking()

                    join pl in db.ProgrammingLanguages.AsNoTracking()
                        on tpl.LanguageId equals pl.LanguageId

                    where
                        tpl.TutorId == tutorId &&
                        pl.Status == true &&
                        (!courseId.HasValue || tpl.CourseId == courseId.Value)

                    select new
                    {
                        course_id = tpl.CourseId,
                        language_id = pl.LanguageId,
                        language_name = pl.LanguageName
                    }
                ).ToListAsync();

                // ---------- STEP 7: STUDENT REVIEWS ----------

                var reviews = feedbacks
                    .Where(f =>
                        f.Rating.HasValue &&
                        !string.IsNullOrWhiteSpace(f.Comment))
                    .Take(10)
                    .Select(f => new
                    {
                        rating = f.Rating,
                        comment = f.Comment,
                        feedback_date = f.FeedbackDate,
                        course_id = f.CourseId
                    })
                    .ToList();

                // ---------- STEP 8: RESPONSE ----------

                return Ok(new
                {
                    tutor_id = tutor.TutorId,
                    tutor_name = tutor.TutorName,

                    // No profile-picture column exists in the schema; the app
                    // keeps using its initials avatar.
                    profile_picture_url = (string?)null,

                    qualification = tutor.Qualification,
                    experience = tutor.Experience,
                    teaching_mode = tutor.TeachingMode,
                    tutor_status = tutor.Status,

                    location = tutor.Location,
                    latitude = tutor.Latitude,
                    longitude = tutor.Longitude,
                    tutor_radius = tutor.Radius,

                    average_rating = averageRating,
                    total_reviews = totalReviews,

                    selected_course_id = courseId,
                    selected_course_rating = courseAverageRating,
                    selected_course_total_reviews = courseTotalReviews,

                    courses = courses,
                    previous_teachers = previousTeachers,
                    programming_languages = languages,
                    reviews = reviews
                });
            }
            catch (Exception ex)
            {
                Console.WriteLine("TUTOR PROFILE ERROR: " + ex.ToString());

                return StatusCode(500, new
                {
                    message = "An error occurred while loading the tutor profile.",
                    error = ex.Message
                });
            }
        }

        [Authorize]
        [HttpGet("search-non-visiting-tutors")]
        public async Task<IActionResult> SearchNonVisitingTutors(int courseId, string sortBy = "feedback")
        {
            try
            {
                // =====================================================
                // STEP 0: VERIFY STUDENT
                // =====================================================

                var userIdClaim = User.FindFirst(
                    System.Security.Claims.ClaimTypes.NameIdentifier);

                if (userIdClaim == null ||
                    !int.TryParse(userIdClaim.Value, out int userId))
                {
                    return Unauthorized(new
                    {
                        message = "Invalid token or user ID."
                    });
                }

                var student = await db.Students
                    .FirstOrDefaultAsync(s => s.UserId == userId);

                if (student == null)
                {
                    return Unauthorized(new
                    {
                        message = "Student account not found."
                    });
                }

                int studentId = student.StudentId;

                // =====================================================
                // STEP 1: VALIDATE COURSE
                // =====================================================

                var selectedCourseTitle = await db.Courses
                    .Where(c => c.CourseId == courseId)
                    .Select(c => c.CourseTitle)
                    .FirstOrDefaultAsync();
                var courseExists = selectedCourseTitle != null;

                if (!courseExists)
                {
                    return NotFound(new
                    {
                        message = "Course not found."
                    });
                }

                // =====================================================
                // STEP 1.5: LOAD STUDENT'S ENROLLED COURSE PLAN
                //
                // The plan saved at enrollment decides how many common
                // weekly slots a tutor must share with the student
                // before the tutor is shown in the results:
                //
                //   1   -> Normal       16 weeks x 1 class/week -> 1 slot
                //   2   -> Accelerated   8 weeks x 2 classes/week -> 2 slots
                //   4   -> Accelerated   4 weeks x 4 classes/week -> 4 slots
                // =====================================================

                var enrollment = await db.StudentCourses
                    .AsNoTracking()
                    .FirstOrDefaultAsync(sc =>
                        sc.StudentId == studentId &&
                        sc.CourseId == courseId);

                int requiredSlotsPerWeek =
                    enrollment?.SelectedClassesPerWeek ?? 1;

                if (requiredSlotsPerWeek < 1)
                {
                    requiredSlotsPerWeek = 1;
                }

                string enrolledPlanType =
                    enrollment?.SelectedPlanType ?? "Normal";

                // =====================================================
                // STEP 2: NORMALIZE SORT
                // =====================================================

                sortBy = (sortBy ?? "feedback").Trim().ToLower();

                var validSortOptions = new[]
                {
                    "institute", "feedback", "grade", "fee"
                };

                if (!validSortOptions.Contains(sortBy))
                {
                    sortBy = "feedback";
                }

                // =====================================================
                // STEP 3: LOAD STUDENT SCHEDULES
                // =====================================================

                var studentSchedules = await db.StudentSchedules
                    .Where(x => x.StudentId == studentId)
                    .ToListAsync();

                if (studentSchedules.Count == 0)
                {
                    return NotFound(new
                    {
                        message = "Student has no schedules defined."
                    });
                }

                // =====================================================
                // STEP 4: LOAD ACCEPTED REQUESTS
                // =====================================================

                var acceptedRequests = await db.Requests
                    .Where(r => r.Status == "Accepted")
                    .Select(r => new
                    {
                        r.TutorId,
                        r.Day,
                        r.Time,
                        r.RequestType,
                        r.ClassDate
                    })
                    .ToListAsync();

                // =====================================================
                // STEP 5: LOAD ACTIVE LT ROOMS
                // =====================================================

                var ltRooms = await db.LtRooms
                    .Where(r => r.Status == "Active")
                    .Select(r => new
                    {
                        r.LtRoomId,
                        r.RoomName,
                        r.Capacity,
                        r.Status
                    })
                    .ToListAsync();

                // =====================================================
                // STEP 5.1: LOAD LT ROOM SCHEDULES
                // =====================================================

                var ltRoomSchedules = await db.LtRoomSchedules
                    .Where(x => x.Status == "Available")
                    .ToListAsync();

                // =====================================================
                // STEP 5.2: LOAD ACTIVE LT BOOKINGS
                // =====================================================

                var ltBookings = await db.LtRoomBookings
                    .Where(x => x.Status == "Booked")
                    .Select(x => new
                    {
                        x.LtBookingId,
                        x.LtRoomId,
                        x.TutorId,
                        x.CourseId,
                        x.StudyGroupId,
                        x.Day,
                        x.StartTime,
                        x.EndTime,
                        x.ClassDate,
                        x.Status
                    })
                    .ToListAsync();

                // =====================================================
                // STEP 5.3: LOAD NON-VISITING TUTOR SCHEDULES
                // =====================================================

                var allTutorSchedules =
                    await
                    (
                        from sch in db.Schedules

                        join t in db.Tutors
                            on sch.TutorId equals t.TutorId

                        join u in db.Users
                            on t.UserId equals u.UserId

                        join tc in db.TutorCourses
                            on new
                            {
                                TutorId = t.TutorId,
                                CourseId = courseId
                            }
                            equals new
                            {
                                TutorId = tc.TutorId,
                                CourseId = tc.CourseId
                            }

                        join tcr in db.TutorCourseRates
                            on new
                            {
                                TutorId = t.TutorId,
                                CourseId = courseId
                            }
                            equals new
                            {
                                TutorId = tcr.TutorId,
                                CourseId = tcr.CourseId
                            }

                        where
                            tc.CourseId == courseId &&
                            t.TeachingMode == "Non-Visiting" &&
                            (t.Status == "Approved" || t.Status == "Active")

                        select new
                        {
                            TutorId = t.TutorId,
                            Tutor = t,
                            User = u,

                            Institute = tc.Institute,
                            Grade = tc.Grade,

                            // NEW: LAB COMPLETION
                            LabCompleted = tc.LabCompleted,

                            HourlyRate = tcr.HourlyRate,

                            SlotDay = sch.Day,
                            SlotTime = sch.Time
                        }
                    )
                    .ToListAsync();

                // =====================================================
                // STEP 5.4: LOAD PREVIOUS TEACHERS
                // =====================================================

                var previousTeachers = await db.TutorPreviousTeachers
                    .Where(x =>
                        x.CourseId == courseId ||
                        x.CourseId == null)
                    .Select(x => new
                    {
                        x.TutorId,
                        previous_teacher_id = x.PreviousTeacherId,
                        teacher_name = x.TeacherName,
                        institute = x.Institute,
                        course_id = x.CourseId,
                        study_year = x.StudyYear,
                        description = x.Description
                    })
                    .ToListAsync();

                var previousTeachersLookup = previousTeachers
                    .GroupBy(x => x.TutorId)
                    .ToDictionary(
                        g => g.Key,
                        g => g.Select(x => (object)new
                        {
                            x.previous_teacher_id,
                            x.teacher_name,
                            x.institute,
                            x.course_id,
                            x.study_year,
                            x.description
                        }).ToList());

                // =====================================================
                // STEP 5.5: LOAD PROGRAMMING LANGUAGES
                // =====================================================

                var programmingLanguages =
                    await
                    (
                        from tpl in db.TutorCourseProgrammingLanguages

                        join pl in db.ProgrammingLanguages
                            on tpl.LanguageId equals pl.LanguageId

                        where
                            tpl.CourseId == courseId &&
                            pl.Status == true

                        select new
                        {
                            tpl.TutorId,
                            language_id = pl.LanguageId,
                            language_name = pl.LanguageName
                        }
                    )
                    .ToListAsync();

                var programmingLanguagesLookup = programmingLanguages
                    .GroupBy(x => x.TutorId)
                    .ToDictionary(
                        g => g.Key,
                        g => g.Select(x => (object)new
                        {
                            x.language_id,
                            x.language_name
                        }).ToList());

                Console.WriteLine(
                    $"NON-VISITING TUTOR SLOTS: {allTutorSchedules.Count}");

                // =====================================================
                // STEP 6: FIND COMMON SLOTS
                // =====================================================

                var tutorsWithCommonSlots = allTutorSchedules
                    .GroupBy(x => x.TutorId)
                    .Select(g =>
                    {
                        var tutorSlots = g.ToList();

                        var commonSlots = new List<TutorAvailableSlotDto>();

                        foreach (var ts in tutorSlots)
                        {
                            foreach (var ss in studentSchedules)
                            {
                                // CHECK DAY

                                if (NormalizeDay(ts.SlotDay) !=
                                    NormalizeDay(ss.Day))
                                {
                                    continue;
                                }

                                // CHECK TIME

                                if (NormalizeTime(ts.SlotTime) !=
                                    NormalizeTime(ss.Time))
                                {
                                    continue;
                                }

                                // PARSE TIME

                                if (!TryParseTimeRange(
                                    ts.SlotTime,
                                    out TimeSpan tutorStartTime,
                                    out TimeSpan tutorEndTime))
                                {
                                    continue;
                                }

                                // CHECK ACCEPTED REQUEST OVERLAP

                                var request = acceptedRequests.FirstOrDefault(r =>
                                    r.TutorId == ts.TutorId &&
                                    NormalizeDay(r.Day) == NormalizeDay(ts.SlotDay) &&
                                    (
                                        (
                                            TryParseTimeRange(
                                                r.Time,
                                                out TimeSpan requestStartTime,
                                                out TimeSpan requestEndTime)
                                            &&
                                            IsTimeOverlapping(
                                                tutorStartTime,
                                                tutorEndTime,
                                                TimeOnly.FromTimeSpan(requestStartTime),
                                                TimeOnly.FromTimeSpan(requestEndTime))
                                        )
                                        ||
                                        (
                                            !TryParseTimeRange(r.Time, out _, out _) &&
                                            NormalizeTime(r.Time) == NormalizeTime(ts.SlotTime)
                                        )
                                    ));

                                // NORMAL CLASS BLOCKS SLOT

                                if (request != null &&
                                    string.Equals(
                                        request.RequestType,
                                        "Normal",
                                        StringComparison.OrdinalIgnoreCase))
                                {
                                    continue;
                                }

                                // =================================================
                                // FIND AVAILABLE LT ROOM
                                // =================================================

                                var availableLtRoom = ltRooms
                                    .Select(room =>
                                    {
                                        var roomSchedules = ltRoomSchedules
                                            .Where(ls =>
                                                ls.LtRoomId == room.LtRoomId &&
                                                NormalizeDay(ls.Day) ==
                                                    NormalizeDay(ts.SlotDay) &&
                                                NormalizeTime(ls.Time) ==
                                                    NormalizeTime(ts.SlotTime))
                                            .ToList();

                                        if (!roomSchedules.Any())
                                        {
                                            return null;
                                        }

                                        int bookedCount = ltBookings.Count(b =>
                                            b.LtRoomId == room.LtRoomId &&
                                            NormalizeDay(b.Day) ==
                                                NormalizeDay(ts.SlotDay) &&
                                            IsTimeOverlapping(
                                                tutorStartTime,
                                                tutorEndTime,
                                                b.StartTime,
                                                b.EndTime));

                                        int capacity =
                                            room.Capacity > 0
                                                ? room.Capacity
                                                : 3;

                                        if (bookedCount >= capacity)
                                        {
                                            return null;
                                        }

                                        return new
                                        {
                                            LtRoomId = room.LtRoomId,
                                            RoomName = room.RoomName,
                                            Capacity = capacity,
                                            BookedCount = bookedCount,
                                            RemainingCapacity =
                                                capacity - bookedCount
                                        };
                                    })
                                    .FirstOrDefault(x => x != null);

                                // NO AVAILABLE LT ROOM

                                if (availableLtRoom == null)
                                {
                                    continue;
                                }

                                // =================================================
                                // RESCHEDULE / PRESCHEDULE
                                // =================================================

                                if (request != null)
                                {
                                    commonSlots.Add(
                                        new TutorAvailableSlotDto
                                        {
                                            day = ts.SlotDay,
                                            time = ts.SlotTime,

                                            is_available = false,

                                            availability_message =
                                                $"Available in {availableLtRoom.RoomName}. " +
                                                $"{availableLtRoom.RemainingCapacity} " +
                                                "LT place(s) remaining.",

                                            request_type = request.RequestType,
                                            class_date = request.ClassDate,

                                            lt_room_id =
                                                availableLtRoom.LtRoomId,

                                            lt_room_name =
                                                availableLtRoom.RoomName,

                                            lt_room_capacity =
                                                availableLtRoom.Capacity,

                                            lt_booked_count =
                                                availableLtRoom.BookedCount,

                                            lt_remaining_capacity =
                                                availableLtRoom.RemainingCapacity
                                        });

                                    continue;
                                }

                                // =================================================
                                // AVAILABLE SLOT
                                // =================================================

                                commonSlots.Add(
                                    new TutorAvailableSlotDto
                                    {
                                        day = ts.SlotDay,
                                        time = ts.SlotTime,

                                        is_available = true,

                                        availability_message =
                                            $"Available in {availableLtRoom.RoomName}. " +
                                            $"{availableLtRoom.RemainingCapacity} " +
                                            "LT place(s) remaining.",

                                        request_type = "",
                                        class_date = null,

                                        lt_room_id =
                                            availableLtRoom.LtRoomId,

                                        lt_room_name =
                                            availableLtRoom.RoomName,

                                        lt_room_capacity =
                                            availableLtRoom.Capacity,

                                        lt_booked_count =
                                            availableLtRoom.BookedCount,

                                        lt_remaining_capacity =
                                            availableLtRoom.RemainingCapacity
                                    });
                            }
                        }

                        // REMOVE DUPLICATE SLOTS

                        commonSlots = commonSlots
                            .GroupBy(x => new { x.day, x.time })
                            .Select(x => x.First())
                            .ToList();

                        var first = tutorSlots.First();

                        return new
                        {
                            TutorId = g.Key,

                            Tutor = first.Tutor,
                            User = first.User,

                            Institute = first.Institute,
                            Grade = first.Grade,

                            // NEW
                            LabCompleted = first.LabCompleted,

                            HourlyRate = first.HourlyRate,

                            CommonSlots = commonSlots
                        };
                    })
                    // PLAN FILTER: a tutor is only shown when they share
                    // at least the number of AVAILABLE common weekly slots
                    // required by the student's enrolled course plan
                    // (1 slot for Normal, 2 for Fast track 8x2,
                    //  4 for Fast track 4x4).
                    .Where(x =>
                        x.CommonSlots.Count(s => s.is_available) >=
                        requiredSlotsPerWeek)
                    .ToList();

                // =====================================================
                // STEP 7: GET FEEDBACK / RATINGS
                // =====================================================

                var tutorRatings = await db.Feedbacks
                    .Where(f =>
                        f.FeedbackBy == "Student" &&
                        f.CourseId == courseId)
                    .GroupBy(f => f.TutorId)
                    .Select(g => new
                    {
                        TutorId = g.Key,
                        AverageRating = g.Average(x => x.Rating),
                        TotalReviews = g.Count()
                    })
                    .ToListAsync();

                var ratingsLookup = tutorRatings.ToDictionary(r => r.TutorId);

                // =====================================================
                // STEP 8: BUILD RESULT & OPTIONAL TRAVEL ESTIMATE
                // =====================================================

                bool studentHasLocation = TravelTimeService.IsValidCoordinate(
                    student.Latitude,
                    student.Longitude);

                var nonVisitingTravelEstimates = new Dictionary<int, TravelEstimateResult>();

                if (studentHasLocation)
                {
                    var travelTargets = tutorsWithCommonSlots
                        .Where(x => TravelTimeService.IsValidCoordinate(x.Tutor.Latitude, x.Tutor.Longitude))
                        .Select(x => new TravelDestination(
                            x.TutorId,
                            x.Tutor.Latitude!.Value,
                            x.Tutor.Longitude!.Value))
                        .ToList();

                    if (travelTargets.Count > 0)
                    {
                        nonVisitingTravelEstimates = await _travelTimeService.GetDrivingTravelEstimatesAsync(
                            student.Latitude!.Value,
                            student.Longitude!.Value,
                            travelTargets,
                            HttpContext?.RequestAborted ?? CancellationToken.None);
                    }
                }

                var result = tutorsWithCommonSlots
                    .Select(x =>
                    {
                        bool tutorHasLocation = TravelTimeService.IsValidCoordinate(
                            x.Tutor.Latitude,
                            x.Tutor.Longitude);

                        double? distanceKm = null;
                        int? travelTimeMinutes = null;
                        string travelStatus;
                        string? travelMessage;

                        if (!tutorHasLocation)
                        {
                            travelStatus = "location_unavailable";
                            travelMessage = "Tutor location is unavailable.";
                        }
                        else if (!studentHasLocation)
                        {
                            travelStatus = "location_unavailable";
                            travelMessage = "Student location is unavailable.";
                        }
                        else if (nonVisitingTravelEstimates.TryGetValue(x.TutorId, out var estimate))
                        {
                            travelStatus = estimate.Status;
                            travelMessage = estimate.Message;

                            if (estimate.DistanceKm.HasValue || estimate.TravelTimeMinutes.HasValue)
                            {
                                distanceKm = estimate.DistanceKm;
                                travelTimeMinutes = estimate.TravelTimeMinutes;
                            }
                        }
                        else
                        {
                            travelStatus = "routing_error";
                            travelMessage = "Unable to calculate road travel time right now.";
                        }

                        ratingsLookup.TryGetValue(
                            x.TutorId,
                            out var ratingInfo);

                        double averageRating =
                            ratingInfo != null
                                ? Math.Round((double)ratingInfo.AverageRating, 1)
                                : 0;

                        int totalReviews =
                            ratingInfo?.TotalReviews ?? 0;

                        // PREVIOUS TEACHERS

                        object tutorPreviousTeachers =
                            previousTeachersLookup.TryGetValue(
                                x.TutorId,
                                out var teachers)
                                ? teachers
                                : new List<object>();

                        // PROGRAMMING LANGUAGES

                        object tutorProgrammingLanguages =
                            programmingLanguagesLookup.TryGetValue(
                                x.TutorId,
                                out var languages)
                                ? languages
                                : new List<object>();

                        return new
                        {
                            tutor_id = x.TutorId,

                            tutor_name = x.User.FullName,

                            location = x.Tutor.Location,
                            latitude = tutorHasLocation ? x.Tutor.Latitude : (double?)null,
                            longitude = tutorHasLocation ? x.Tutor.Longitude : (double?)null,
                            is_location_available = tutorHasLocation,
                            // No profile image field/path exists in the current SQL schema.
                            profile_picture_url = (string?)null,
                            subject = selectedCourseTitle,
                            distance = distanceKm,
                            distance_km = distanceKm,
                            travel_time_minutes = travelTimeMinutes,
                            travel_mode = "driving",
                            travel_status = travelStatus,
                            travel_message = travelMessage,

                            qualification = x.Tutor.Qualification,

                            experience = x.Tutor.Experience,

                            teaching_mode = x.Tutor.TeachingMode,

                            course_id = courseId,

                            institute = x.Institute,

                            grade = x.Grade,

                            // NEW FIELDS

                            lab_completed = x.LabCompleted,

                            previous_teachers = tutorPreviousTeachers,

                            programming_languages =
                                tutorProgrammingLanguages,

                            hourly_rate = x.HourlyRate,

                            average_rating = averageRating,

                            total_reviews = totalReviews,

                            common_slots = x.CommonSlots
                        };
                    })
                    .ToList();

                // =====================================================
                // STEP 9: SORT
                // =====================================================

                switch (sortBy)
                {
                    case "institute":

                        result = result
                            .OrderBy(x => x.institute ?? "")
                            .ThenByDescending(x => x.average_rating)
                            .ToList();

                        break;

                    case "feedback":

                        result = result
                            .OrderByDescending(x => x.average_rating)
                            .ThenByDescending(x => x.total_reviews)
                            .ToList();

                        break;

                    case "grade":

                        result = result
                            .OrderBy(x => GetGradeOrder(x.grade))
                            .ThenByDescending(x => x.average_rating)
                            .ToList();

                        break;

                    case "fee":

                        result = result
                            .OrderBy(x => x.hourly_rate)
                            .ThenByDescending(x => x.average_rating)
                            .ToList();

                        break;

                    default:

                        result = result
                            .OrderByDescending(x => x.average_rating)
                            .ThenByDescending(x => x.total_reviews)
                            .ToList();

                        break;
                }

                // =====================================================
                // STEP 10: NO RESULT
                // =====================================================

                if (result.Count == 0)
                {
                    return NotFound(new
                    {
                        message =
                            "No approved Non-Visiting tutors are available for this course and selected schedule because no LT room has available capacity."
                    });
                }

                // =====================================================
                // STEP 11: FINAL RESPONSE
                // =====================================================

                return Ok(new
                {
                    sort_by = sortBy,

                    course_id = courseId,

                    teaching_mode = "Non-Visiting",

                    plan_type = enrolledPlanType,

                    required_slots_per_week = requiredSlotsPerWeek,

                    total_tutors = result.Count,

                    tutors = result
                });
            }
            catch (Exception ex)
            {
                Console.WriteLine(
                    "SEARCH NON-VISITING TUTOR ERROR: " + ex.ToString());

                return StatusCode(500, new
                {
                    message =
                        "An error occurred while searching Non-Visiting tutors.",

                    error = ex.Message
                });
            }
        }


        [Authorize]
        [HttpPost("create-request")]
        public async Task<IActionResult> CreateRequest([FromBody] CreateRequestDto dto)
        {
            using var transaction =
                await db.Database.BeginTransactionAsync();

            try
            {
                // =========================================
                // STEP 1: VALIDATE DTO
                // =========================================

                if (dto == null)
                {
                    return BadRequest(new
                    {
                        message = "Invalid request data."
                    });
                }

                if (dto.course_id <= 0)
                {
                    return BadRequest(new
                    {
                        message = "Valid course is required."
                    });
                }

                // =========================================
                // STEP 2: VALIDATE TUTOR REQUESTS
                // =========================================

                if (dto.tutor_requests == null ||
                    dto.tutor_requests.Count == 0)
                {
                    return BadRequest(new
                    {
                        message = "At least one tutor must be selected."
                    });
                }

                // Each tutor must appear only once
                var duplicateTutorIds = dto.tutor_requests
                    .GroupBy(x => x.tutor_id)
                    .Where(g => g.Count() > 1)
                    .Select(g => g.Key)
                    .ToList();

                if (duplicateTutorIds.Any())
                {
                    return BadRequest(new
                    {
                        message = "Duplicate tutors are not allowed.",
                        duplicate_tutor_ids = duplicateTutorIds
                    });
                }

                // =========================================
                // STEP 3: VALIDATE INDIVIDUAL TUTOR SLOTS
                //
                // Each tutor now carries ALL the weekly slots the
                // student selected for them (exactly 1, 2 or 4
                // slots depending on the enrolled course plan).
                // The old single day/time fields are still
                // accepted as a fallback for one-slot plans.
                // =========================================

                var normalizedSlotsByTutor =
                    new Dictionary<int, List<(string Day, string Time)>>();

                foreach (var tutorSlot in dto.tutor_requests)
                {
                    if (tutorSlot.tutor_id <= 0)
                    {
                        return BadRequest(new
                        {
                            message = "Invalid tutor ID."
                        });
                    }

                    // Build the raw slot list for this tutor.

                    var rawSlots = new List<(string? Day, string? Time)>();

                    if (tutorSlot.slots != null &&
                        tutorSlot.slots.Count > 0)
                    {
                        foreach (var slot in tutorSlot.slots)
                        {
                            rawSlots.Add((slot?.day, slot?.time));
                        }
                    }
                    else
                    {
                        // Backward compatibility: old clients
                        // send a single day/time pair.

                        rawSlots.Add((tutorSlot.day, tutorSlot.time));
                    }

                    var tutorSlots =
                        new List<(string Day, string Time)>();

                    foreach (var rawSlot in rawSlots)
                    {
                        if (string.IsNullOrWhiteSpace(rawSlot.Day))
                        {
                            return BadRequest(new
                            {
                                message = $"Day is missing for Tutor ID {tutorSlot.tutor_id}."
                            });
                        }

                        // =====================================
                        // NORMALIZE DAY USING EXISTING HELPER
                        // DO NOT MODIFY NormalizeDay()
                        // =====================================

                        string normalizedDay =
                            NormalizeDay(rawSlot.Day);

                        // Convert normalized day into DayOfWeek
                        if (!Enum.TryParse<DayOfWeek>(
                                normalizedDay,
                                true,
                                out DayOfWeek selectedDay))
                        {
                            return BadRequest(new
                            {
                                message = $"Invalid day for Tutor ID {tutorSlot.tutor_id}.",
                                received_day = rawSlot.Day,
                                normalized_day = normalizedDay,
                                allowed_days = new[]
                                {
                                    "Monday",
                                    "Tuesday",
                                    "Wednesday",
                                    "Thursday",
                                    "Friday",
                                    "Saturday",
                                    "Sunday"
                                }
                            });
                        }

                        if (string.IsNullOrWhiteSpace(rawSlot.Time))
                        {
                            return BadRequest(new
                            {
                                message = $"Time is missing for Tutor ID {tutorSlot.tutor_id}."
                            });
                        }

                        // =====================================
                        // STORE STANDARD DAY FORMAT
                        // =====================================

                        // Sat  -> Saturday
                        // Mon  -> Monday
                        // Tue  -> Tuesday
                        // Wed  -> Wednesday
                        // Thu  -> Thursday
                        // Fri  -> Friday
                        // Sun  -> Sunday

                        // =====================================
                        // NORMALIZE TIME
                        // =====================================

                        // Keep original display format but remove
                        // unnecessary leading/trailing spaces.

                        string slotTime = rawSlot.Time.Trim();

                        // The time must be a parseable range
                        // because it is stored as start/end in
                        // the Request_Slot table.

                        if (!TryParseTimeRange(
                                slotTime,
                                out TimeSpan slotStartTime,
                                out TimeSpan slotEndTime))
                        {
                            return BadRequest(new
                            {
                                message =
                                    "Invalid time format. Use a range like 4:00-5:00 pm.",

                                tutor_id = tutorSlot.tutor_id,

                                time = slotTime
                            });
                        }

                        tutorSlots.Add(
                            (selectedDay.ToString(), slotTime));
                    }

                    // =========================================
                    // DUPLICATE SLOT CHECK WITHIN THE TUTOR
                    // =========================================

                    bool hasDuplicateSlot = tutorSlots
                        .GroupBy(s =>
                            NormalizeDay(s.Day) + "|" +
                            NormalizeTime(s.Time))
                        .Any(g => g.Count() > 1);

                    if (hasDuplicateSlot)
                    {
                        return BadRequest(new
                        {
                            message =
                                "Duplicate slots are not allowed " +
                                $"for Tutor ID {tutorSlot.tutor_id}."
                        });
                    }

                    normalizedSlotsByTutor[tutorSlot.tutor_id] =
                        tutorSlots;
                }

                // =========================================
                // STEP 4: VALIDATE LEARNING MODE
                // =========================================

                if (string.IsNullOrWhiteSpace(dto.learning_mode))
                {
                    return BadRequest(new
                    {
                        message = "Learning mode is required."
                    });
                }

                string learningMode = dto.learning_mode.Trim();

                if (!string.Equals(
                        learningMode,
                        "FullTime",
                        StringComparison.OrdinalIgnoreCase) &&
                    !string.Equals(
                        learningMode,
                        "SpecificTime",
                        StringComparison.OrdinalIgnoreCase))
                {
                    return BadRequest(new
                    {
                        message = "Invalid learning mode. Use FullTime or SpecificTime."
                    });
                }

                if (string.Equals(
                        learningMode,
                        "SpecificTime",
                        StringComparison.OrdinalIgnoreCase))
                {
                    if (!dto.learning_duration.HasValue ||
                        dto.learning_duration.Value <= 0 ||
                        string.IsNullOrWhiteSpace(dto.learning_duration_unit))
                    {
                        return BadRequest(new
                        {
                            message = "Learning duration and unit are required."
                        });
                    }

                    string durationUnit =
                        dto.learning_duration_unit.Trim();

                    if (!new[] { "Days", "Weeks", "Months" }
                        .Contains(durationUnit, StringComparer.OrdinalIgnoreCase))
                    {
                        return BadRequest(new
                        {
                            message = "Invalid learning duration unit. Use Days, Weeks or Months."
                        });
                    }

                    dto.learning_duration_unit =
                        char.ToUpper(durationUnit[0]) +
                        durationUnit.Substring(1).ToLower();
                }

                // =========================================
                // STEP 5: GET LOGGED-IN STUDENT
                // =========================================

                var userIdClaim =
                    User.FindFirst(ClaimTypes.NameIdentifier)?.Value;

                if (!int.TryParse(userIdClaim, out int userId))
                {
                    return Unauthorized(new
                    {
                        message = "Invalid user ID."
                    });
                }

                var student = await db.Students
                    .FirstOrDefaultAsync(s => s.UserId == userId);

                if (student == null)
                {
                    return NotFound(new
                    {
                        message = "Student not found."
                    });
                }

                // =========================================
                // STEP 6: GET COURSE
                // =========================================

                var course = await db.Courses
                    .FirstOrDefaultAsync(c =>
                        c.CourseId == dto.course_id);

                if (course == null)
                {
                    return NotFound(new
                    {
                        message = "Course not found."
                    });
                }

                // Use the plan saved at enrollment; never trust plan fields sent by a client.
                var enrollment = await db.StudentCourses.AsNoTracking()
                    .FirstOrDefaultAsync(sc => sc.StudentId == student.StudentId && sc.CourseId == dto.course_id);
                if (enrollment == null)
                    return BadRequest(new { message = "Enroll in this course before requesting a tutor." });

                var planType = enrollment.SelectedPlanType;
                var requestedWeeks = enrollment.SelectedDurationWeeks ?? 0;
                var requestedClassesPerWeek = enrollment.SelectedClassesPerWeek ?? 0;
                bool validPlan = (planType == "Normal" && requestedWeeks == 16 && requestedClassesPerWeek == 1)
                    || (planType == "Accelerated" && requestedWeeks == 8 && requestedClassesPerWeek == 2)
                    || (planType == "Accelerated" && requestedWeeks == 4 && requestedClassesPerWeek == 4);
                if (!validPlan || enrollment.SelectedTotalClasses != 16)
                    return BadRequest(new { message = "This enrollment has no valid course plan. Contact an administrator." });

                const int originalWeeks = 16;
                const int originalClassesPerWeek = 1;
                const int originalTotalClasses = 16;

                // =========================================
                // STEP 6.5: ENFORCE EXACT SLOT COUNT PER TUTOR
                //
                //   Plan 1   (Normal)      -> exactly 1 slot/week
                //   Plan 2.1 (Accelerated) -> exactly 2 slots/week
                //   Plan 2.2 (Accelerated) -> exactly 4 slots/week
                // =========================================

                int requiredSlotsPerWeek = requestedClassesPerWeek;

                foreach (var tutorSlot in dto.tutor_requests)
                {
                    var tutorSlotList =
                        normalizedSlotsByTutor[tutorSlot.tutor_id];

                    if (tutorSlotList.Count != requiredSlotsPerWeek)
                    {
                        return BadRequest(new
                        {
                            message =
                                $"Your plan requires exactly {requiredSlotsPerWeek} slot(s) per week. " +
                                $"You selected {tutorSlotList.Count} slot(s) for Tutor ID {tutorSlot.tutor_id}.",

                            tutor_id = tutorSlot.tutor_id,

                            required_slots_per_week =
                                requiredSlotsPerWeek,

                            selected_slots = tutorSlotList.Count
                        });
                    }
                }

                // =========================================
                // STEP 10: VALIDATE START DATE
                // =========================================

                DateOnly startDate =
                    dto.start_date ??
                    DateOnly.FromDateTime(DateTime.Today);

                DateOnly today =
                    DateOnly.FromDateTime(DateTime.Today);

                if (startDate < today)
                {
                    return BadRequest(new
                    {
                        message = "Start date cannot be in the past."
                    });
                }

                // =========================================
                // STEP 11: VALIDATE ALL SELECTED TUTORS
                // =========================================

                var selectedTutorIds = dto.tutor_requests
                    .Select(x => x.tutor_id)
                    .ToList();

                var tutors = await db.Tutors
                    .Where(t => selectedTutorIds.Contains(t.TutorId))
                    .ToListAsync();

                var missingTutorIds = selectedTutorIds
                    .Except(tutors.Select(t => t.TutorId))
                    .ToList();

                if (missingTutorIds.Any())
                {
                    return NotFound(new
                    {
                        message = "One or more tutors were not found.",
                        missing_tutor_ids = missingTutorIds
                    });
                }

                // =========================================
                // STEP 11.5: VALIDATE SLOTS ARE COMMON AND FREE
                //
                // Every selected slot must be common to BOTH the
                // student's schedule and the tutor's schedule,
                // and must not collide with any accepted class
                // of that tutor.
                // =========================================

                var studentScheduleRows = await db.StudentSchedules
                    .Where(s => s.StudentId == student.StudentId)
                    .ToListAsync();

                var tutorScheduleRows = await db.Schedules
                    .Where(s =>
                        s.TutorId != null &&
                        selectedTutorIds.Contains(s.TutorId.Value))
                    .ToListAsync();

                var acceptedClassRequests = await db.Requests
                    .Where(r =>
                        r.Status == "Accepted" &&
                        r.TutorId != null &&
                        selectedTutorIds.Contains(r.TutorId.Value))
                    .ToListAsync();

                foreach (var tutorSlot in dto.tutor_requests)
                {
                    var tutorScheduleRowsForTutor =
                        tutorScheduleRows
                            .Where(s =>
                                s.TutorId == tutorSlot.tutor_id)
                            .ToList();

                    foreach (var slot in
                        normalizedSlotsByTutor[tutorSlot.tutor_id])
                    {
                        // -------------------------------------
                        // SLOT MUST BE IN THE STUDENT SCHEDULE
                        // -------------------------------------

                        bool commonWithStudent =
                            studentScheduleRows.Any(s =>
                                NormalizeDay(s.Day) ==
                                    NormalizeDay(slot.Day) &&
                                NormalizeTime(s.Time) ==
                                    NormalizeTime(slot.Time));

                        if (!commonWithStudent)
                        {
                            return BadRequest(new
                            {
                                message =
                                    "Slot is not in your own schedule " +
                                    $"(Tutor ID {tutorSlot.tutor_id}): " +
                                    $"{slot.Day} {slot.Time}."
                            });
                        }

                        // -----------------------------------
                        // SLOT MUST BE IN THE TUTOR SCHEDULE
                        // -----------------------------------

                        bool commonWithTutor =
                            tutorScheduleRowsForTutor.Any(s =>
                                NormalizeDay(s.Day) ==
                                    NormalizeDay(slot.Day) &&
                                NormalizeTime(s.Time) ==
                                    NormalizeTime(slot.Time));

                        if (!commonWithTutor)
                        {
                            return BadRequest(new
                            {
                                message =
                                    "Slot is not in the tutor's schedule " +
                                    $"(Tutor ID {tutorSlot.tutor_id}): " +
                                    $"{slot.Day} {slot.Time}."
                            });
                        }

                        // -------------------------------------
                        // SLOT MUST NOT HIT AN ACCEPTED CLASS
                        // -------------------------------------

                        bool blockedByAcceptedClass =
                            acceptedClassRequests.Any(r =>
                                r.TutorId == tutorSlot.tutor_id &&
                                NormalizeDay(r.Day) ==
                                    NormalizeDay(slot.Day) &&
                                (
                                    (
                                        TryParseTimeRange(
                                            r.Time,
                                            out TimeSpan bookedStart,
                                            out TimeSpan bookedEnd) &&
                                        TryParseTimeRange(
                                            slot.Time,
                                            out TimeSpan slotStart,
                                            out TimeSpan slotEnd) &&
                                        slotStart < bookedEnd &&
                                        bookedStart < slotEnd
                                    )
                                    ||
                                    (
                                        !TryParseTimeRange(
                                            r.Time,
                                            out _,
                                            out _) &&
                                        NormalizeTime(r.Time) ==
                                            NormalizeTime(slot.Time)
                                    )
                                ));

                        if (blockedByAcceptedClass)
                        {
                            return BadRequest(new
                            {
                                message =
                                    "Slot overlaps an accepted class of this tutor " +
                                    $"(Tutor ID {tutorSlot.tutor_id}): " +
                                    $"{slot.Day} {slot.Time}."
                            });
                        }
                    }
                }

                // =========================================
                // STEP 12: CHECK EXISTING SEARCHING GROUP
                // =========================================

                var existingGroup = await db.RequestGroups
                    .FirstOrDefaultAsync(g =>
                        g.StudentId == student.StudentId &&
                        g.CourseId == dto.course_id &&
                        g.Status == "Searching");

                if (existingGroup != null)
                {
                    return BadRequest(new
                    {
                        message = "You already have an active tutor request.",
                        request_group_id = existingGroup.RequestGroupId
                    });
                }

                // =========================================
                // STEP 13: CREATE REQUEST GROUP
                // =========================================

                var group = new RequestGroup
                {
                    StudentId = student.StudentId,

                    CourseId = dto.course_id,

                    CreatedDate = DateTime.Now,

                    Status = "Searching",

                    CurrentRequestId = null
                };

                db.RequestGroups.Add(group);

                await db.SaveChangesAsync();

                // =========================================
                // STEP 14: CREATE COURSE PLAN
                // =========================================

                var plan = new RequestCoursePlan
                {
                    RequestGroupId = group.RequestGroupId,

                    OriginalDurationWeeks = originalWeeks,

                    OriginalClassesPerWeek =
                        originalClassesPerWeek,

                    RequestedDurationWeeks = requestedWeeks,

                    RequestedClassesPerWeek =
                        requestedClassesPerWeek,

                    TotalClasses = originalTotalClasses,

                    PlanType = planType,

                    StartDate = startDate,

                    TargetEndDate = null,

                    Status = "Pending",

                    CreatedDate = DateTime.Now
                };

                db.RequestCoursePlans.Add(plan);

                await db.SaveChangesAsync();

                // =========================================
                // STEP 15: CREATE INDIVIDUAL TUTOR REQUESTS
                // =========================================

                DateTime now = DateTime.Now;

                var requests = new List<Request>();

                for (int i = 0; i < dto.tutor_requests.Count; i++)
                {
                    var tutorSlot = dto.tutor_requests[i];

                    bool isFirstTutor = i == 0;

                    // =====================================
                    // FIND FIRST CLASS DATE FOR THIS TUTOR
                    // =====================================

                    // Each tutor can have different weekly slots.
                    // The first selected slot is the primary slot
                    // and is kept on Request.Day/Time for backward
                    // compatibility with existing screens.

                    var tutorSelectedSlots =
                        normalizedSlotsByTutor[tutorSlot.tutor_id];

                    DayOfWeek selectedDay =
                        Enum.Parse<DayOfWeek>(
                            tutorSelectedSlots[0].Day,
                            true);

                    int daysToAdd =
                        ((int)selectedDay -
                         (int)startDate.DayOfWeek + 7) % 7;

                    DateOnly tutorClassDate =
                        startDate.AddDays(daysToAdd);

                    // =====================================
                    // CREATE REQUEST
                    // =====================================

                    var tutorRequest = new Request
                    {
                        StudentId = student.StudentId,

                        TutorId = tutorSlot.tutor_id,

                        CourseId = dto.course_id,

                        // IMPORTANT:
                        // Each tutor gets their own time.
                        // Primary slot = first selected slot.
                        Time = tutorSelectedSlots[0].Time,

                        RequestDate = now,

                        Status = isFirstTutor
                            ? "Pending"
                            : "Queued",

                        // Individual tutor class date
                        ClassDate = tutorClassDate,

                        // Individual tutor day
                        // (primary slot = first selected slot)
                        Day = tutorSelectedSlots[0].Day,

                        RequestType = "Normal",

                        ParentRequestId = null,

                        LearningMode = learningMode,

                        LearningDuration =
                            string.Equals(
                                learningMode,
                                "SpecificTime",
                                StringComparison.OrdinalIgnoreCase)
                                ? dto.learning_duration
                                : null,

                        LearningDurationUnit =
                            string.Equals(
                                learningMode,
                                "SpecificTime",
                                StringComparison.OrdinalIgnoreCase)
                                ? dto.learning_duration_unit
                                : null,

                        RequestGroupId = group.RequestGroupId,

                        TutorSequence = i + 1,

                        // Only first tutor receives request immediately
                        ResponseDeadline = isFirstTutor
                            ? now.AddMinutes(2)
                            : null
                    };

                    requests.Add(tutorRequest);
                }

                db.Requests.AddRange(requests);

                await db.SaveChangesAsync();

                // =========================================
                // STEP 15.1: STORE ALL SELECTED WEEKLY SLOTS
                //
                // Request_Slot keeps every weekly slot the
                // student selected for the tutor (1, 2 or 4
                // slots according to the enrolled plan).
                // The tutor acceptance flow uses these slots
                // as the final weekly class schedule.
                // =========================================

                var requestSlotRows = new List<RequestSlot>();

                foreach (var tutorRequest in requests)
                {
                    foreach (var slot in
                        normalizedSlotsByTutor[
                            tutorRequest.TutorId!.Value])
                    {
                        TryParseTimeRange(
                            slot.Time,
                            out TimeSpan slotStartTime,
                            out TimeSpan slotEndTime);

                        requestSlotRows.Add(new RequestSlot
                        {
                            RequestId = tutorRequest.RequestId,

                            Day = slot.Day,

                            StartTime =
                                TimeOnly.FromTimeSpan(slotStartTime),

                            EndTime =
                                TimeOnly.FromTimeSpan(slotEndTime),

                            CreatedDate = DateTime.Now
                        });
                    }
                }

                db.RequestSlots.AddRange(requestSlotRows);

                await db.SaveChangesAsync();

                // =========================================
                // STEP 16: SET CURRENT REQUEST
                // =========================================

                group.CurrentRequestId =
                    requests[0].RequestId;

                await db.SaveChangesAsync();

                // =========================================
                // STEP 17: COMMIT TRANSACTION
                // =========================================

                await transaction.CommitAsync();

                foreach (var dispatched in requests.Where(r => r.Status == "Pending"))
                    await _notificationService.TryNotifyNewTutorRequestAsync(dispatched.RequestId);

                // =========================================
                // STEP 18: RESPONSE
                // =========================================

                return Ok(new
                {
                    success = true,

                    message = "Tutor requests created successfully. Each tutor has their own selected day and time.",

                    request_group_id = group.RequestGroupId,

                    request_id = requests[0].RequestId,

                    plan_id = plan.PlanId,

                    current_tutor_id = requests[0].TutorId,

                    current_tutor_sequence =
                        requests[0].TutorSequence,

                    total_tutors = requests.Count,

                    response_deadline =
                        requests[0].ResponseDeadline,

                    status = requests[0].Status,

                    plan_type = planType,

                    required_slots_per_week =
                        requiredSlotsPerWeek,

                    original_duration_weeks = originalWeeks,

                    original_classes_per_week =
                        originalClassesPerWeek,

                    requested_duration_weeks = requestedWeeks,

                    requested_classes_per_week =
                        requestedClassesPerWeek,

                    total_classes = originalTotalClasses,

                    start_date = startDate,

                    // Return each tutor's individual selection
                    tutor_requests = requests.Select(r => new
                    {
                        request_id = r.RequestId,

                        tutor_id = r.TutorId,

                        tutor_sequence = r.TutorSequence,

                        // Primary slot (first selected slot)
                        day = r.Day,

                        time = r.Time,

                        class_date = r.ClassDate,

                        status = r.Status,

                        response_deadline = r.ResponseDeadline,

                        // ALL weekly slots selected by the
                        // student for this tutor
                        slots = normalizedSlotsByTutor[
                                r.TutorId!.Value]
                            .Select(s => new
                            {
                                day = s.Day,

                                time = s.Time
                            })
                            .ToList()
                    }).ToList()
                });
            }
            catch (Exception ex)
            {
                await transaction.RollbackAsync();

                return StatusCode(500, new
                {
                    message = "Error while creating tutor requests.",

                    error = ex.InnerException?.Message ?? ex.Message
                });
            }
        }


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
                // Find Student
                var student = await db.Students
                    .FirstOrDefaultAsync(s => s.UserId == userId);

                if (student == null)
                {
                    return NotFound(new
                    {
                        success = false,
                        message = "Student not found"
                    });
                }
                // Fetch Student Classes
                var classes = await (
                    from r in db.Requests
                    join t in db.Tutors
                        on r.TutorId equals t.TutorId
                    join tu in db.Users
                        on t.UserId equals tu.UserId
                    join c in db.Courses
                        on r.CourseId equals c.CourseId
                    where r.StudentId == student.StudentId
                          && r.Status == "Accepted"
                    orderby r.ClassDate descending
                    select new
                    {
                        request_id = r.RequestId,
                        tutor_id = t.TutorId,
                        tutor_name = tu.FullName,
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
                    message = "Student classes fetched successfully",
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

        /// <summary>
        /// Ends one active student/tutor course relationship. Billing and all
        /// release changes are performed atomically by CourseLeaveService.
        /// </summary>
        [Authorize(Roles = "Student")]
        [HttpPost("leave-course")]
        public async Task<IActionResult> LeaveCourse(
            [FromBody] LeaveCourseRequest? request,
            CancellationToken cancellationToken)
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
                    "Student",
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

        //Today Classes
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

                var student = await db.Students
                    .FirstOrDefaultAsync(s => s.UserId == userId);

                if (student == null)
                {
                    return NotFound(new
                    {
                        success = false,
                        message = "Student not found"
                    });
                }

                var today = DateOnly.FromDateTime(DateTime.Today);

                var classes = await (
                    from r in db.Requests
                    join t in db.Tutors
                        on r.TutorId equals t.TutorId
                    join tu in db.Users
                        on t.UserId equals tu.UserId
                    join c in db.Courses
                        on r.CourseId equals c.CourseId
                    where r.StudentId == student.StudentId
                          && r.Status == "Accepted"
                          && r.ClassDate == today
                    orderby r.Time
                    select new
                    {
                        request_id = r.RequestId,
                        tutor_id = t.TutorId,
                        tutor_name = tu.FullName,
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

        // ============================================================
        // 1. GET ALL AVAILABLE SLOTS FOR RE-SCHEDULE / PRE-SCHEDULE
        // ============================================================

        [HttpGet("available-slots/{requestId}/{requestType}")]
        public async Task<IActionResult> GetAvailableRescheduleSlots(int requestId, string requestType)
        {
            try
            {
                // ==========================================
                // STEP 1: GET ORIGINAL REQUEST
                // ==========================================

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

                // ==========================================
                // STEP 2: VALIDATE REQUEST TYPE
                // ==========================================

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

                // ==========================================
                // STEP 3: GET ORIGINAL DATE AND DAY
                // ==========================================

                DateOnly originalDate = request.ClassDate.Value;

                DateOnly today = DateOnly.FromDateTime(DateTime.Today);

                string originalDay = NormalizeDay(
                    originalDate.DayOfWeek.ToString());

                // ==========================================
                // STEP 4: GET TUTOR SCHEDULES
                // ==========================================

                var tutorSchedules = await db.Schedules
                    .AsNoTracking()
                    .Where(x => x.TutorId == request.TutorId)
                    .ToListAsync();

                // ==========================================
                // STEP 5: GET STUDENT SCHEDULES
                // ==========================================

                var studentSchedules = await db.StudentSchedules
                    .AsNoTracking()
                    .Where(x => x.StudentId == request.StudentId)
                    .ToListAsync();

                if (!tutorSchedules.Any() || !studentSchedules.Any())
                {
                    return Ok(new
                    {
                        requestId,
                        requestType,
                        originalClassDate = originalDate,
                        originalDay,
                        totalAvailableSlots = 0,
                        availableSlots = new List<AvailableSlotDto>()
                    });
                }

                // ==========================================
                // STEP 6: GET ACCEPTED CLASSES
                // EXCLUDE ORIGINAL REQUEST
                // ==========================================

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

                // ==========================================
                // STEP 7: FIND COMMON WEEKDAY AND TIME SLOTS
                // ==========================================

                var matchingSlots = new List<(string Day, string Time)>();

                foreach (var tutorSlot in tutorSchedules)
                {
                    string tutorDay = NormalizeDay(tutorSlot.Day);

                    // Only original class weekday
                    if (tutorDay != originalDay)
                        continue;

                    string tutorTime = NormalizeTime(tutorSlot.Time);

                    // Check student has same weekday and time
                    bool studentHasSameSlot = studentSchedules.Any(s =>
                        NormalizeDay(s.Day) == originalDay &&
                        NormalizeTime(s.Time) == tutorTime
                    );

                    if (!studentHasSameSlot)
                        continue;

                    // Prevent duplicate slots
                    bool alreadyAdded = matchingSlots.Any(s =>
                        NormalizeTime(s.Time) == tutorTime
                    );

                    if (alreadyAdded)
                        continue;

                    matchingSlots.Add((
                        originalDay,
                        tutorSlot.Time
                    ));
                }

                if (!matchingSlots.Any())
                {
                    return Ok(new
                    {
                        requestId,
                        requestType,
                        originalClassDate = originalDate,
                        originalDay,
                        totalAvailableSlots = 0,
                        availableSlots = new List<AvailableSlotDto>()
                    });
                }

                // ==========================================
                // STEP 8: GENERATE CANDIDATE DATES
                // AND CHECK AVAILABLE SLOTS
                // ==========================================
                // Scan a wide window (120 days) instead of only a few
                // occurrences, so free dates beyond a fully-booked
                // weekly series are still found.

                List<AvailableSlotDto> availableSlots = new();

                DateOnly scanStart;
                DateOnly scanEnd;

                if (isReschedule)
                {
                    // RE-SCHEDULE:
                    // Scan forward from the original date (or today)
                    // up to 120 days ahead.

                    DateOnly anchorDate =
                        originalDate > today ? originalDate : today;

                    scanStart = anchorDate.AddDays(1);

                    scanEnd = today.AddDays(120);
                }
                else
                {
                    // PRE-SCHEDULE:
                    // Scan backward from the day before the original
                    // date, but never before today.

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

                        string selectedTime = NormalizeTime(slot.Time);

                        // ----------------------------------
                        // CHECK TUTOR AVAILABILITY
                        // ----------------------------------

                        bool tutorAvailable = tutorSchedules.Any(t =>
                            NormalizeDay(t.Day) == originalDay &&
                            NormalizeTime(t.Time) == selectedTime
                        );

                        if (!tutorAvailable)
                            continue;

                        // ----------------------------------
                        // CHECK STUDENT AVAILABILITY
                        // ----------------------------------

                        bool studentAvailable = studentSchedules.Any(s =>
                            NormalizeDay(s.Day) == originalDay &&
                            NormalizeTime(s.Time) == selectedTime
                        );

                        if (!studentAvailable)
                            continue;

                        // ----------------------------------
                        // CHECK ACCEPTED CLASS CONFLICTS
                        // ----------------------------------

                        bool isBooked = bookedRequests.Any(x =>
                            x.ClassDate == currentDate &&
                            NormalizeTime(x.Time) == selectedTime
                        );

                        if (isBooked)
                            continue;

                        // ----------------------------------
                        // PREVENT DUPLICATES
                        // ----------------------------------

                        bool alreadyAdded = availableSlots.Any(x =>
                            DateOnly.FromDateTime(x.ClassDate) ==
                                currentDate &&
                            NormalizeTime(x.Time) == selectedTime
                        );

                        if (alreadyAdded)
                            continue;

                        // ----------------------------------
                        // ADD AVAILABLE SLOT
                        // ----------------------------------

                        availableSlots.Add(new AvailableSlotDto
                        {
                            Day = currentDate.DayOfWeek.ToString(),

                            Time = slot.Time,

                            ClassDate =
                                currentDate.ToDateTime(TimeOnly.MinValue)
                        });
                    }
                }

                // ==========================================
                // STEP 10: SORT AVAILABLE SLOTS
                // ==========================================

                var sortedSlots = availableSlots
                    .OrderBy(x => x.ClassDate)
                    .ThenBy(x => x.Time)
                    .ToList();

                // ==========================================
                // STEP 11: RETURN RESPONSE
                // ==========================================

                return Ok(new
                {
                    requestId = request.RequestId,

                    requestType = requestType,

                    originalClassDate = originalDate,

                    originalDay = originalDay,

                    totalAvailableSlots = sortedSlots.Count,

                    availableSlots = sortedSlots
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
        // 2. CREATE RE-SCHEDULE REQUEST (STUDENT)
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

                // ==========================================
                // STEP 2: GET ORIGINAL AND SELECTED DATE
                // ==========================================

                DateOnly originalDate = oldRequest.ClassDate.Value;

                DateOnly newDate =
                    DateOnly.FromDateTime(dto.NewClassDate);

                DateOnly today =
                    DateOnly.FromDateTime(DateTime.Today);

                string expectedDay =
                    NormalizeDay(originalDate.DayOfWeek.ToString());

                string selectedDay = NormalizeDay(dto.Day);

                string selectedTime = NormalizeTime(dto.Time);

                // ==========================================
                // STEP 3: VALIDATE RESCHEDULE DATE
                // ==========================================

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
                // STEP 4: GET TUTOR SCHEDULES
                // ==========================================

                var tutorSchedules = await db.Schedules
                    .AsNoTracking()
                    .Where(x => x.TutorId == oldRequest.TutorId)
                    .ToListAsync();

                // ==========================================
                // STEP 5: GET STUDENT SCHEDULES
                // ==========================================

                var studentSchedules = await db.StudentSchedules
                    .AsNoTracking()
                    .Where(x => x.StudentId == oldRequest.StudentId)
                    .ToListAsync();

                // ==========================================
                // STEP 6: CHECK TUTOR AVAILABILITY
                // ==========================================

                bool tutorAvailable = tutorSchedules.Any(x =>
                    NormalizeDay(x.Day) == selectedDay &&
                    NormalizeTime(x.Time) == selectedTime
                );

                // ==========================================
                // STEP 7: CHECK STUDENT AVAILABILITY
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
                // STEP 8: CHECK ACCEPTED CLASS CONFLICT
                // ==========================================

                var bookedRequests = await db.Requests
                    .AsNoTracking()
                    .Where(x =>
                        x.Status == "Accepted" &&
                        x.RequestId != oldRequest.RequestId &&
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
                // STEP 9: CHECK DUPLICATE PENDING REQUEST
                // ==========================================

                bool pendingExists = await db.Requests.AnyAsync(x =>
                    x.ParentRequestId == dto.ParentRequestId &&
                    x.RequestType == "Reschedule" &&
                    (
                        x.Status == "Pending" ||
                        x.Status == "RequestedByStudent"
                    ));

                if (pendingExists)
                {
                    return BadRequest(
                        "A reschedule request is already pending.");
                }

                // ==========================================
                // STEP 10: CREATE NEW REQUEST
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

                    Status = "RequestedByStudent",

                    RequestType = "Reschedule",

                    ParentRequestId = oldRequest.RequestId,

                    RequestDate = DateTime.Now,

                    // COPY ORIGINAL REQUEST DETAILS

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
                // STEP 11: RESPONSE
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
        // 3. CREATE PRE-SCHEDULE REQUEST (STUDENT)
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

                // ==========================================
                // STEP 2: GET ORIGINAL AND SELECTED DATE
                // ==========================================

                DateOnly originalDate = oldRequest.ClassDate.Value;

                DateOnly newDate =
                    DateOnly.FromDateTime(dto.NewClassDate);

                DateOnly today =
                    DateOnly.FromDateTime(DateTime.Today);

                string expectedDay =
                    NormalizeDay(originalDate.DayOfWeek.ToString());

                string selectedDay = NormalizeDay(dto.Day);

                string selectedTime = NormalizeTime(dto.Time);

                // ==========================================
                // STEP 3: VALIDATE PRESCHEDULE DATE
                // ==========================================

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
                // STEP 4: GET TUTOR SCHEDULES
                // ==========================================

                var tutorSchedules = await db.Schedules
                    .AsNoTracking()
                    .Where(x => x.TutorId == oldRequest.TutorId)
                    .ToListAsync();

                // ==========================================
                // STEP 5: GET STUDENT SCHEDULES
                // ==========================================

                var studentSchedules = await db.StudentSchedules
                    .AsNoTracking()
                    .Where(x => x.StudentId == oldRequest.StudentId)
                    .ToListAsync();

                // ==========================================
                // STEP 6: CHECK TUTOR AVAILABILITY
                // ==========================================

                bool tutorAvailable = tutorSchedules.Any(x =>
                    NormalizeDay(x.Day) == selectedDay &&
                    NormalizeTime(x.Time) == selectedTime
                );

                // ==========================================
                // STEP 7: CHECK STUDENT AVAILABILITY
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
                // STEP 8: CHECK ACCEPTED CLASS CONFLICT
                // ==========================================

                var bookedRequests = await db.Requests
                    .AsNoTracking()
                    .Where(x =>
                        x.Status == "Accepted" &&
                        x.RequestId != oldRequest.RequestId &&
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
                // STEP 9: CHECK DUPLICATE PENDING REQUEST
                // ==========================================

                bool pendingExists = await db.Requests.AnyAsync(x =>
                    x.ParentRequestId == dto.ParentRequestId &&
                    x.RequestType == "Preschedule" &&
                    (
                        x.Status == "Pending" ||
                        x.Status == "RequestedByStudent"
                    ));

                if (pendingExists)
                {
                    return BadRequest(
                        "A preschedule request is already pending.");
                }

                // ==========================================
                // STEP 10: CREATE NEW REQUEST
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

                    Status = "RequestedByStudent",

                    RequestType = "Preschedule",

                    ParentRequestId = oldRequest.RequestId,

                    RequestDate = DateTime.Now,

                    // COPY ORIGINAL REQUEST DETAILS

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
                // STEP 11: RESPONSE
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

        [Authorize]
        [HttpGet("my-profile")]
        public async Task<IActionResult> GetStudentProfile()
        {
            try
            {
                var userIdClaim = User.FindFirst(ClaimTypes.NameIdentifier);

                if (userIdClaim == null)
                    return Unauthorized(new { message = "Invalid token" });

                int userId = int.Parse(userIdClaim.Value);

                var studentData = await db.Students
                    .Include(s => s.User)
                    .Where(s => s.UserId == userId)
                    .Select(s => new
                    {
                        student_id = s.StudentId,
                        full_name = s.User.FullName,
                        email = s.User.Email,
                        cnic = s.User.Cnic,
                        phone = s.User.Phone,
                        location = s.Location,
                        latitude = s.Latitude,
                        longitude = s.Longitude
                    })
                    .FirstOrDefaultAsync();

                if (studentData == null)
                    return NotFound(new { message = "Student not found" });

                return Ok(studentData);
            }
            catch (Exception ex)
            {
                Console.WriteLine("ERROR: " + ex.Message);

                return StatusCode(500, new
                {
                    message = "Internal server error",
                    error = ex.Message
                });
            }
        }

        //Accept re-Schedule request sended by Tutor
        [HttpPost("accept-reschedule/{requestId}")]
        public async Task<IActionResult> AcceptReschedule(int requestId)
        {
            var newRequest = await db.Requests
                .FirstOrDefaultAsync(x => x.RequestId == requestId);

            if (newRequest == null)
                return NotFound();

            var oldRequest = await db.Requests
                .FirstOrDefaultAsync(x =>
                    x.RequestId == newRequest.ParentRequestId);

            if (oldRequest == null)
                return NotFound("Old request not found");

            // ACCEPT NEW CLASS
            newRequest.Status = "Accepted";

            // OLD CLASS REPLACED
            oldRequest.Status = "Rescheduled";

            await db.SaveChangesAsync();
            await _notificationService.TryNotifyClassRescheduledAsync(newRequest.RequestId);

            return Ok(new
            {
                message = "Class rescheduled successfully"
            });
        }

        [HttpPost("accept-preschedule/{requestId}")]
        public async Task<IActionResult> AcceptPreschedule(int requestId)
        {
            var request = await db.Requests
                .FirstOrDefaultAsync(x => x.RequestId == requestId);

            if (request == null)
                return NotFound();

            request.Status = "Accepted";

            await db.SaveChangesAsync();
            await _notificationService.TryNotifyClassRescheduledAsync(request.RequestId);

            return Ok(new
            {
                message = "Pre-schedule accepted successfully"
            });
        }

        [Authorize]
        [HttpGet("pre-reschedule-requests")]
        public async Task<IActionResult> GetPreRescheduleRequests()
        {
            try
            {
                // =====================================
                // STEP 1: GET USER ID FROM TOKEN
                // =====================================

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

                // =====================================
                // STEP 2: GET STUDENT
                // =====================================

                var student = await db.Students
                    .AsNoTracking()
                    .FirstOrDefaultAsync(x =>
                        x.UserId == userId);

                if (student == null)
                {
                    return NotFound(new
                    {
                        message = "Student not found"
                    });
                }

                // =====================================
                // STEP 3: GET RESCHEDULE / PRESCHEDULE
                // REQUESTS WITH ORIGINAL CLASS DATE
                // =====================================

                var requests = await (

                    from r in db.Requests

                    join c in db.Courses
                        on r.CourseId equals c.CourseId

                    join t in db.Tutors
                        on r.TutorId equals t.TutorId

                    join u in db.Users
                        on t.UserId equals u.UserId

                    // LEFT JOIN ORIGINAL REQUEST
                    join originalRequest in db.Requests
                        on r.ParentRequestId equals
                           (int?)originalRequest.RequestId
                        into originalRequests

                    from originalRequest in originalRequests.DefaultIfEmpty()

                    where
                        r.StudentId == student.StudentId
                        &&
                        r.Status == "RequestedByTutor"
                        &&
                        (
                            r.RequestType == "Reschedule"
                            ||
                            r.RequestType == "Preschedule"
                        )

                    orderby r.RequestDate descending

                    select new
                    {
                        request_id = r.RequestId,

                        parent_request_id = r.ParentRequestId,

                        tutor_name = u.FullName,

                        course_name = c.CourseTitle,

                        day = r.Day,

                        time = r.Time,

                        // Newly selected class date
                        class_date = r.ClassDate,

                        // Original class date:
                        // First use original_class_date column.
                        // If NULL, get date from parent request.
                        original_class_date =
                            r.OriginalClassDate ??
                            (originalRequest != null
                                ? originalRequest.ClassDate
                                : null),

                        request_type = r.RequestType,

                        status = r.Status,

                        request_date = r.RequestDate
                    }

                ).ToListAsync();

                // =====================================
                // STEP 4: RETURN RESPONSE
                // =====================================

                return Ok(new
                {
                    totalRequests = requests.Count,

                    requests = requests
                });
            }
            catch (Exception ex)
            {
                return StatusCode(500, new
                {
                    message = "Error getting reschedule requests.",

                    error = ex.Message,

                    inner =
                        ex.InnerException != null
                            ? ex.InnerException.Message
                            : ""
                });
            }
        }

        [HttpPost("reject-request/{requestId}")]
        public async Task<IActionResult> RejectRequest(int requestId)
        {
            var request = await db.Requests
                .FirstOrDefaultAsync(x => x.RequestId == requestId);

            if (request == null)
                return NotFound("Request not found");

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
                message = "Request rejected successfully"
            });
        }

        [Authorize]
        [HttpGet("student-class-history")]
        public async Task<IActionResult> GetStudentClassHistory()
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

                // Find Student using UserId
                var student = await db.Students
                    .FirstOrDefaultAsync(s => s.UserId == userId);

                if (student == null)
                {
                    return NotFound(new
                    {
                        success = false,
                        message = "Student not found"
                    });
                }

                int studentId = student.StudentId;

                // Fetch Completed Classes
                var history = await (
                    from r in db.Requests

                    join t in db.Tutors
                        on r.TutorId equals t.TutorId

                    join tu in db.Users
                        on t.UserId equals tu.UserId

                    join c in db.Courses
                        on r.CourseId equals c.CourseId

                    where r.StudentId == studentId
                          && r.Status == "Complete"

                    orderby r.ClassDate descending

                    select new
                    {
                        request_id = r.RequestId,

                        tutor_id = t.TutorId,
                        tutor_name = tu.FullName,

                        student_id = r.StudentId,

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
                    message = "Student class history fetched successfully",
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

        [Authorize]
        [HttpGet("my-tutors")]
        public async Task<IActionResult> GetMyTutors()
        {
            var userIdClaim = User.FindFirst(ClaimTypes.NameIdentifier);

            if (userIdClaim == null)
                return Unauthorized(new { message = "Invalid token" });

            int userId = int.Parse(userIdClaim.Value);

            var student = await db.Students
                .FirstOrDefaultAsync(s => s.UserId == userId);

            if (student == null)
                return NotFound(new { message = "Student not found" });

            var tutors = await db.Requests
                .Where(r =>
                    r.StudentId == student.StudentId &&
                    (r.Status == "Accepted" || r.Status == "Complete"))
                .Select(r => new StudentTutorCourseDto
                {
                    TutorId = r.Tutor.TutorId,

                    TutorName = r.Tutor.User.FullName,

                    CourseId = r.CourseId.Value,

                    CourseName = r.Course.CourseTitle,

                    IsCompleted = db.TutorCourses
                        .Where(tc =>
                            tc.TutorId == r.TutorId &&
                            tc.CourseId == r.CourseId)
                        .Select(tc => tc.IsCompleted)
                        .FirstOrDefault(),

                    CompletedDate = db.TutorCourses
                        .Where(tc =>
                            tc.TutorId == r.TutorId &&
                            tc.CourseId == r.CourseId)
                        .Select(tc => tc.CompletedDate)
                        .FirstOrDefault(),

                    FeedbackGiven =
                        db.Feedbacks.Any(f =>
                            f.StudentId == student.StudentId &&
                            f.TutorId == r.TutorId &&
                            f.CourseId == r.CourseId &&
                            f.FeedbackBy == "Student"),

                    Grade = db.StudentCourses
                        .Where(sc =>
                            sc.StudentId == student.StudentId &&
                            sc.CourseId == r.CourseId)
                        .Select(sc => sc.Grade)
                        .FirstOrDefault()
                })
                .Distinct()
                .ToListAsync();

            return Ok(tutors);
        }

        [Authorize]
        [HttpPost("save-grade")]
        public async Task<IActionResult> SaveGrade([FromBody] StudentGradeRequest request)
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

                var student = await db.Students
                    .FirstOrDefaultAsync(x => x.UserId == userId);

                if (student == null)
                {
                    return NotFound(new
                    {
                        success = false,
                        message = "Student not found."
                    });
                }

                if (string.IsNullOrWhiteSpace(request.Grade))
                {
                    return BadRequest(new
                    {
                        success = false,
                        message = "Grade is required."
                    });
                }

                var studentCourse = await db.StudentCourses
                    .FirstOrDefaultAsync(x =>
                        x.StudentId == student.StudentId &&
                        x.CourseId == request.CourseId);

                if (studentCourse == null)
                {
                    studentCourse = new StudentCourse
                    {
                        StudentId = student.StudentId,
                        CourseId = request.CourseId,
                        Grade = request.Grade.Trim().ToUpper()
                    };

                    db.StudentCourses.Add(studentCourse);
                }
                else
                {
                    studentCourse.Grade = request.Grade.Trim().ToUpper();
                }

                await db.SaveChangesAsync();

                return Ok(new
                {
                    success = true,
                    message = "Grade saved successfully.",
                    grade = studentCourse.Grade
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
        [HttpPost("give-feedback")]
        public async Task<IActionResult> GiveFeedback([FromBody] StudentFeedbackRequest request)
        {
            var userIdClaim = User.FindFirst(ClaimTypes.NameIdentifier);

            if (userIdClaim == null)
                return Unauthorized(new { message = "Invalid token" });

            int userId = int.Parse(userIdClaim.Value);

            var student = await db.Students
                .FirstOrDefaultAsync(s => s.UserId == userId);

            if (student == null)
                return NotFound();

            bool exists = await db.Feedbacks.AnyAsync(f =>
                f.StudentId == student.StudentId &&
                f.TutorId == request.TutorId &&
                f.CourseId == request.CourseId &&
                f.FeedbackBy == "Student");

            if (exists)
            {
                return BadRequest(new
                {
                    message = "Feedback already submitted"
                });
            }

            Feedback feedback = new Feedback
            {
                StudentId = student.StudentId,
                TutorId = request.TutorId,
                CourseId = request.CourseId,
                Rating = request.Rating,
                Comment = request.Comment,
                FeedbackBy = "Student",
                FeedbackDate = DateTime.UtcNow
            };

            db.Feedbacks.Add(feedback);

            await db.SaveChangesAsync();

            return Ok(new
            {
                message = "Feedback submitted successfully"
            });
        }

        //tp get how many notifications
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

            var student = await db.Students
                .FirstOrDefaultAsync(s => s.UserId == userId);

            if (student == null)
                return NotFound(new
                {
                    message = "Student not found"
                });

            var count = await db.Requests.CountAsync(x =>
                x.StudentId == student.StudentId &&
                x.Status == "RequestedByTutor" &&
                (
                    x.RequestType == "Reschedule" ||
                    x.RequestType == "Preschedule"
                )
            );

            return Ok(new
            {
                count
            });
        }
        // =========================================================

        [Authorize]
        [HttpPost("upload-course-content")]
        [Consumes("multipart/form-data")]
        [RequestSizeLimit(100 * 1024 * 1024)]
        [RequestFormLimits(MultipartBodyLengthLimit = 100 * 1024 * 1024)]
        public async Task<IActionResult> UploadCourseContent([FromForm] UploadCourseContentDto model)
        {
            var savedFiles = new List<string>();

            try
            {
                Console.WriteLine("=================================");
                Console.WriteLine("COURSE CONTENT UPLOAD RECEIVED");
                Console.WriteLine("Content-Type: " + Request.ContentType);
                Console.WriteLine("Content-Length: " + Request.ContentLength);
                Console.WriteLine("Course ID: " + model?.course_id);
                Console.WriteLine("Total Files: " + model?.files?.Count);
                Console.WriteLine("=================================");

                // =========================================
                // 1. GET LOGGED-IN STUDENT
                // =========================================

                var userIdClaim =
                    User.FindFirst(ClaimTypes.NameIdentifier)?.Value;

                if (string.IsNullOrWhiteSpace(userIdClaim))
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
                        message = "Invalid user token."
                    });
                }

                var student = await db.Students
                    .FirstOrDefaultAsync(s => s.UserId == userId);

                if (student == null)
                {
                    return NotFound(new
                    {
                        message = "Student not found."
                    });
                }

                // =========================================
                // 2. VALIDATE COURSE
                // =========================================

                if (model == null || model.course_id <= 0)
                {
                    return BadRequest(new
                    {
                        message = "Invalid course ID."
                    });
                }

                var course = await db.Courses
                    .FirstOrDefaultAsync(c =>
                        c.CourseId == model.course_id);

                if (course == null)
                {
                    return NotFound(new
                    {
                        message = "Course not found."
                    });
                }

                // =========================================
                // 3. CHECK STUDENT ENROLLMENT
                // =========================================

                var studentCourse =
                    await db.StudentCourses.FirstOrDefaultAsync(sc =>
                        sc.StudentId == student.StudentId &&
                        sc.CourseId == model.course_id);

                if (studentCourse == null)
                {
                    return BadRequest(new
                    {
                        message =
                            "Student is not enrolled in this course."
                    });
                }

                // =========================================
                // 4. VALIDATE FILES
                // =========================================

                if (model.files == null || model.files.Count == 0)
                {
                    return BadRequest(new
                    {
                        message = "Please select at least one file."
                    });
                }

                const long maxFileSize = 100 * 1024 * 1024;
                const long maxTotalSize = 100 * 1024 * 1024;

                string[] allowedExtensions =
                {
            ".pdf",
            ".doc",
            ".docx",
            ".jpg",
            ".jpeg",
            ".png"
        };

                long totalSize = 0;

                foreach (var file in model.files)
                {
                    if (file == null || file.Length == 0)
                    {
                        return BadRequest(new
                        {
                            message = "One of the selected files is empty."
                        });
                    }

                    if (file.Length > maxFileSize)
                    {
                        return BadRequest(new
                        {
                            message =
                                $"File {file.FileName} exceeds 100 MB."
                        });
                    }

                    totalSize += file.Length;

                    string extension =
                        Path.GetExtension(file.FileName)
                            .ToLowerInvariant();

                    if (!allowedExtensions.Contains(extension))
                    {
                        return BadRequest(new
                        {
                            message =
                                $"File {file.FileName} has an invalid format."
                        });
                    }
                }

                if (totalSize > maxTotalSize)
                {
                    return BadRequest(new
                    {
                        message =
                            "Total upload size cannot exceed 100 MB."
                    });
                }

                // =========================================
                // 5. SAVE ALL FILES
                // =========================================

                var uploadedContents =
                    new List<StudentCourseContent>();

                foreach (var file in model.files)
                {
                    Console.WriteLine("Saving: " + file.FileName);

                    string filePath = await SaveCourseContent(
                        file,
                        student.StudentId,
                        model.course_id
                    );

                    if (string.IsNullOrWhiteSpace(filePath) ||
                        filePath == "Invalid")
                    {
                        throw new Exception(
                            $"Unable to save file: {file.FileName}");
                    }

                    savedFiles.Add(filePath);

                    var content = new StudentCourseContent
                    {
                        StudentId = student.StudentId,

                        CourseId = model.course_id,

                        // Automatically generate title
                        // from original filename

                        Title = Path.GetFileNameWithoutExtension(
                            file.FileName),

                        Description =
                            string.IsNullOrWhiteSpace(model.description)
                                ? null
                                : model.description.Trim(),

                        FileName = Path.GetFileName(file.FileName),

                        FilePath = filePath,

                        UploadedDate = DateTime.Now
                    };

                    uploadedContents.Add(content);
                }

                // =========================================
                // 6. SAVE DATABASE RECORDS
                // =========================================

                db.StudentCourseContents.AddRange(uploadedContents);

                await db.SaveChangesAsync();

                Console.WriteLine(
                    "ALL COURSE CONTENT SAVED SUCCESSFULLY");

                // =========================================
                // 7. RESPONSE
                // =========================================

                return Ok(new
                {
                    status = "Success",

                    message =
                        "All course content uploaded successfully.",

                    totalUploaded = uploadedContents.Count,

                    data = uploadedContents.Select(c => new
                    {
                        content_id = c.ContentId,

                        student_id = c.StudentId,

                        course_id = c.CourseId,

                        course_title = course.CourseTitle,

                        title = c.Title,

                        description = c.Description,

                        file_name = c.FileName,

                        file_path = c.FilePath,

                        uploaded_date = c.UploadedDate
                    }).ToList()
                });
            }
            catch (Exception ex)
            {
                Console.WriteLine("=================================");
                Console.WriteLine("COURSE CONTENT UPLOAD ERROR");
                Console.WriteLine(ex.ToString());
                Console.WriteLine("=================================");

                // =========================================
                // ROLLBACK PHYSICAL FILES
                // =========================================

                foreach (var path in savedFiles)
                {
                    DeletePhysicalCourseContentFile(path);
                }

                return StatusCode(500, new
                {
                    message =
                        ex.InnerException?.Message ?? ex.Message
                });
            }
        }


        // =========================================================
        // UPDATE COURSE CONTENT
        // PUT: /api/Student/update-course-content/{contentId}
        // =========================================================

        [Authorize]
        [HttpPut("update-course-content/{contentId}")]
        [Consumes("multipart/form-data")]
        [RequestSizeLimit(100 * 1024 * 1024)]
        [RequestFormLimits(MultipartBodyLengthLimit = 100 * 1024 * 1024)]
        public async Task<IActionResult> UpdateCourseContent(int contentId, [FromForm] UpdateCourseContentDto model)
        {
            string? newFilePath = null;

            try
            {
                // =========================================
                // 1. GET LOGGED-IN STUDENT
                // =========================================

                var userIdClaim =
                    User.FindFirst(ClaimTypes.NameIdentifier)?.Value;

                if (!int.TryParse(userIdClaim, out int userId))
                {
                    return Unauthorized(new
                    {
                        message = "Invalid user token."
                    });
                }

                var student = await db.Students
                    .FirstOrDefaultAsync(s => s.UserId == userId);

                if (student == null)
                {
                    return NotFound(new
                    {
                        message = "Student not found."
                    });
                }

                if (contentId <= 0 || model == null)
                {
                    return BadRequest(new
                    {
                        message = "Invalid request."
                    });
                }

                // =========================================
                // 2. GET STUDENT'S OWN CONTENT
                // =========================================

                var content = await db.StudentCourseContents
                    .FirstOrDefaultAsync(c =>
                        c.ContentId == contentId &&
                        c.StudentId == student.StudentId);

                if (content == null)
                {
                    return NotFound(new
                    {
                        message = "Course content not found."
                    });
                }

                // =========================================
                // 3. UPDATE TITLE
                // =========================================

                if (model.title != null)
                {
                    if (string.IsNullOrWhiteSpace(model.title))
                    {
                        return BadRequest(new
                        {
                            message = "Title cannot be empty."
                        });
                    }

                    content.Title = model.title.Trim();
                }

                // =========================================
                // 4. UPDATE DESCRIPTION
                // =========================================

                if (model.description != null)
                {
                    content.Description =
                        string.IsNullOrWhiteSpace(model.description)
                            ? null
                            : model.description.Trim();
                }

                // =========================================
                // 5. REPLACE FILE IF SELECTED
                // =========================================

                string? oldFilePath = null;

                if (model.file != null)
                {
                    const long maxFileSize = 100 * 1024 * 1024;

                    string[] allowedExtensions =
                    {
                ".pdf",
                ".doc",
                ".docx",
                ".jpg",
                ".jpeg",
                ".png"
            };

                    if (model.file.Length == 0)
                    {
                        return BadRequest(new
                        {
                            message = "Selected file is empty."
                        });
                    }

                    if (model.file.Length > maxFileSize)
                    {
                        return BadRequest(new
                        {
                            message = "File cannot exceed 100 MB."
                        });
                    }

                    string extension =
                        Path.GetExtension(model.file.FileName)
                            .ToLowerInvariant();

                    if (!allowedExtensions.Contains(extension))
                    {
                        return BadRequest(new
                        {
                            message = "Invalid file format."
                        });
                    }

                    // Save new file first

                    newFilePath = await SaveCourseContent(
                        model.file,
                        student.StudentId,
                        content.CourseId
                    );

                    if (string.IsNullOrWhiteSpace(newFilePath) ||
                        newFilePath == "Invalid")
                    {
                        newFilePath = null;

                        return BadRequest(new
                        {
                            message = "Unable to upload new file."
                        });
                    }

                    oldFilePath = content.FilePath;

                    content.FileName =
                        Path.GetFileName(model.file.FileName);

                    content.FilePath = newFilePath;

                    // Generate title automatically if not provided

                    if (string.IsNullOrWhiteSpace(model.title))
                    {
                        content.Title =
                            Path.GetFileNameWithoutExtension(
                                model.file.FileName);
                    }
                }

                // =========================================
                // 6. SAVE DATABASE CHANGES
                // =========================================

                await db.SaveChangesAsync();

                // Database save successful.
                // New file is now being used.

                newFilePath = null;

                // =========================================
                // 7. DELETE OLD FILE
                // =========================================

                if (!string.IsNullOrWhiteSpace(oldFilePath))
                {
                    DeletePhysicalCourseContentFile(oldFilePath);
                }

                // =========================================
                // 8. RESPONSE
                // =========================================

                return Ok(new
                {
                    status = "Success",

                    message = "Course content updated successfully.",

                    data = new
                    {
                        content_id = content.ContentId,

                        student_id = content.StudentId,

                        course_id = content.CourseId,

                        title = content.Title,

                        description = content.Description,

                        file_name = content.FileName,

                        file_path = content.FilePath,

                        uploaded_date = content.UploadedDate
                    }
                });
            }
            catch (Exception ex)
            {
                // Remove new file if database update fails

                if (!string.IsNullOrEmpty(newFilePath))
                {
                    DeletePhysicalCourseContentFile(newFilePath);
                }

                Console.WriteLine(
                    "UPDATE COURSE CONTENT ERROR: " + ex);

                return StatusCode(500, new
                {
                    message =
                        ex.InnerException?.Message ?? ex.Message
                });
            }
        }

        // =========================================================
        // STUDENT GET OWN COURSE CONTENT
        // GET: /api/Student/my-course-content/{courseId}
        // =========================================================

        [Authorize]
        [HttpGet("my-course-content/{courseId}")]
        public async Task<IActionResult> GetMyCourseContent(int courseId)
        {
            try
            {
                // 1. GET LOGGED-IN STUDENT

                var userIdClaim =
                    User.FindFirst(ClaimTypes.NameIdentifier)?.Value;

                if (!int.TryParse(userIdClaim, out int userId))
                {
                    return Unauthorized(new
                    {
                        message = "Invalid user token."
                    });
                }

                var student = await db.Students
                    .FirstOrDefaultAsync(s => s.UserId == userId);

                if (student == null)
                {
                    return NotFound(new
                    {
                        message = "Student not found."
                    });
                }

                // 2. VALIDATE COURSE ID

                if (courseId <= 0)
                {
                    return BadRequest(new
                    {
                        message = "Invalid course ID."
                    });
                }

                // 3. GET CONTENT

                var content = await db.StudentCourseContents
                    .Where(c =>
                        c.StudentId == student.StudentId &&
                        c.CourseId == courseId)
                    .OrderByDescending(c => c.UploadedDate)
                    .Select(c => new
                    {
                        content_id = c.ContentId,

                        student_id = c.StudentId,

                        course_id = c.CourseId,

                        course_title = c.Course.CourseTitle,

                        title = c.Title,

                        description = c.Description,

                        file_name = c.FileName,

                        file_path = c.FilePath,

                        uploaded_date = c.UploadedDate
                    })
                    .ToListAsync();

                // 4. RESPONSE

                return Ok(new
                {
                    status = "Success",

                    count = content.Count,

                    data = content
                });
            }
            catch (Exception ex)
            {
                return StatusCode(500, new
                {
                    message =
                        ex.InnerException?.Message ?? ex.Message
                });
            }
        }

        // =========================================================
        // DELETE COURSE CONTENT
        // DELETE: /api/Student/delete-course-content/{contentId}
        // =========================================================

        [Authorize]
        [HttpDelete("delete-course-content/{contentId}")]
        public async Task<IActionResult> DeleteCourseContent(int contentId)
        {
            try
            {
                // 1. GET LOGGED-IN STUDENT

                var userIdClaim =
                    User.FindFirst(ClaimTypes.NameIdentifier)?.Value;

                if (!int.TryParse(userIdClaim, out int userId))
                {
                    return Unauthorized(new
                    {
                        message = "Invalid user token."
                    });
                }

                var student = await db.Students
                    .FirstOrDefaultAsync(s => s.UserId == userId);

                if (student == null)
                {
                    return NotFound(new
                    {
                        message = "Student not found."
                    });
                }

                // 2. VALIDATE CONTENT ID

                if (contentId <= 0)
                {
                    return BadRequest(new
                    {
                        message = "Invalid content ID."
                    });
                }

                // 3. FIND STUDENT'S OWN CONTENT

                var content = await db.StudentCourseContents
                    .FirstOrDefaultAsync(c =>
                        c.ContentId == contentId &&
                        c.StudentId == student.StudentId);

                if (content == null)
                {
                    return NotFound(new
                    {
                        message = "Course content not found."
                    });
                }

                // 4. SAVE OLD FILE PATH

                string oldFilePath = content.FilePath;

                // 5. DELETE DATABASE RECORD

                db.StudentCourseContents.Remove(content);

                await db.SaveChangesAsync();

                // 6. DELETE PHYSICAL FILE

                DeletePhysicalCourseContentFile(oldFilePath);

                return Ok(new
                {
                    status = "Success",

                    message = "Course content deleted successfully.",

                    content_id = contentId
                });
            }
            catch (Exception ex)
            {
                return StatusCode(500, new
                {
                    message =
                        ex.InnerException?.Message ?? ex.Message
                });
            }
        }

        // =========================================================
        // DELETE PHYSICAL COURSE CONTENT FILE
        // =========================================================

        private void DeletePhysicalCourseContentFile(string? filePath)
        {
            try
            {
                if (string.IsNullOrWhiteSpace(filePath))
                    return;

                string webRoot = Path.GetFullPath(
                    Path.Combine(
                        Directory.GetCurrentDirectory(),
                        "wwwroot"
                    )
                );

                string relativePath = filePath
                    .TrimStart('/', '\\')
                    .Replace('/', Path.DirectorySeparatorChar);

                string fullPath = Path.GetFullPath(
                    Path.Combine(webRoot, relativePath)
                );

                // SECURITY: PREVENT DELETING OUTSIDE WWWROOT

                string rootPrefix =
                    webRoot.TrimEnd(Path.DirectorySeparatorChar) +
                    Path.DirectorySeparatorChar;

                if (!fullPath.StartsWith(
                    rootPrefix,
                    StringComparison.OrdinalIgnoreCase))
                {
                    return;
                }

                if (System.IO.File.Exists(fullPath))
                {
                    System.IO.File.Delete(fullPath);

                    Console.WriteLine(
                        "Physical file deleted: " + fullPath);
                }
            }
            catch (Exception ex)
            {
                Console.WriteLine(
                    "File deletion error: " + ex.Message);
            }
        }
        // =========================================================
        // STUDENT GET OWN FEE
        // Only students with FeeResponsibility = ByMe
        // =========================================================

        [Authorize]
        [HttpGet("student-fee")]
        public IActionResult GetStudentFee()
        {
            try
            {
                // =====================================================
                // 1. GET LOGGED-IN USER ID FROM JWT
                // =====================================================

                var userIdClaim = User.FindFirst(ClaimTypes.NameIdentifier)?.Value;

                if (string.IsNullOrEmpty(userIdClaim))
                {
                    return Unauthorized("User ID not found.");
                }

                int userId = int.Parse(userIdClaim);


                // =====================================================
                // 2. GET LOGGED-IN STUDENT
                // =====================================================

                var student = db.Students
                    .Include(s => s.User)
                    .FirstOrDefault(s =>
                        s.UserId == userId &&
                        s.FeeResponsibility == "ByMe");

                if (student == null)
                {
                    return Unauthorized(
                        "Student not found or Fee Responsibility is not ByMe."
                    );
                }


                // =====================================================
                // 3. GET ALL FEES OF THIS STUDENT
                // =====================================================

                var fees = (
                    from fee in db.StudentCourseFees

                    join course in db.Courses
                        on fee.CourseId equals course.CourseId

                    join tutor in db.Tutors
                        on fee.TutorId equals tutor.TutorId

                    join tutorUser in db.Users
                        on tutor.UserId equals tutorUser.UserId

                    where fee.StudentId == student.StudentId

                    select new
                    {
                        fee.FeeId,
                        fee.CourseId,
                        fee.TutorId,

                        Course = course.CourseTitle,

                        Tutor = tutorUser.FullName,

                        TotalFee = fee.TotalFee,

                        // Only ACCEPTED payments reduce the balance.
                        // Legacy rows keep tutor_status = 'Received'.
                        Paid = db.Payments
                            .Where(p =>
                                p.FeeId == fee.FeeId &&
                                (p.PaymentStatus == "Accepted" ||
                                 p.TutorStatus == "Received"))
                            .Sum(p => (decimal?)p.Amount) ?? 0
                    }
                ).ToList();


                // =====================================================
                // 4. COURSE-WISE FEE
                //    + Tutor bank account details (where to transfer)
                //    + Payment history / verification status
                //
                // NOTE: Tutor.user_id has NO unique constraint, so one
                // user can own more than one Tutor row. The account is
                // resolved for the exact tutor_id FIRST, then for any
                // Tutor row owned by the SAME user (same person).
                // =====================================================

                var feeTutorIds = fees
                    .Select(x => x.TutorId)
                    .Distinct()
                    .ToList();

                var tutorUserMap = db.Tutors
                    .AsNoTracking()
                    .Where(t => feeTutorIds.Contains(t.TutorId))
                    .ToDictionary(
                        t => t.TutorId,
                        t => t.UserId);

                var activeTutorAccounts = (
                    from a in db.TutorPaymentAccounts

                    join t in db.Tutors
                        on a.TutorId equals t.TutorId

                    where a.IsActive

                    select new
                    {
                        a.AccountId,
                        a.BankName,
                        a.AccountHolderName,
                        a.AccountNumber,
                        a.AccountType,
                        a.TutorId,
                        UserId = t.UserId
                    }
                ).ToList();

                var courseFees = fees.Select(f => new
                {
                    f.FeeId,
                    f.CourseId,
                    f.TutorId,
                    f.Course,
                    f.Tutor,
                    f.TotalFee,
                    f.Paid,

                    Remaining = f.TotalFee - f.Paid,

                    // Active bank account of the tutor for this course
                    // (exact tutor row first, same-user fallback next)
                    TutorAccount = activeTutorAccounts
                        .Where(a =>
                            a.TutorId == f.TutorId ||
                            (tutorUserMap.ContainsKey(f.TutorId) &&
                             tutorUserMap[f.TutorId] != null &&
                             a.UserId == tutorUserMap[f.TutorId]))
                        .OrderByDescending(a =>
                            a.TutorId == f.TutorId)
                        .Select(a => new
                        {
                            a.AccountId,
                            a.BankName,
                            a.AccountHolderName,
                            a.AccountNumber,
                            a.AccountType
                        })
                        .FirstOrDefault(),

                    // All payment submissions for this fee
                    // (Pending / Accepted / Rejected + screenshot + reason)
                    Payments = db.Payments
                        .Where(p => p.FeeId == f.FeeId)
                        .OrderByDescending(p => p.PaymentDate)
                        .Select(p => new
                        {
                            p.PaymentId,
                            p.Amount,
                            p.PaymentType,
                            p.PaymentDate,
                            p.PaymentStatus,
                            p.TutorStatus,
                            p.ParentStatus,
                            p.PaymentProofPath,
                            p.TransactionReference,
                            p.RejectionReason,
                            p.ReviewedAt
                        })
                        .ToList()
                }).ToList();


                // =====================================================
                // 5. STUDENT TOTALS
                // =====================================================

                decimal totalFee = courseFees.Sum(x => x.TotalFee);

                decimal totalPaid = courseFees.Sum(x => x.Paid);

                decimal totalRemaining = courseFees.Sum(x => x.Remaining);


                // =====================================================
                // 6. RETURN STUDENT FEE
                // =====================================================

                return Ok(new
                {
                    StudentId = student.StudentId,

                    StudentName = student.User != null
                        ? student.User.FullName
                        : "Unknown",

                    FeeResponsibility = student.FeeResponsibility,

                    TotalFee = totalFee,

                    TotalPaid = totalPaid,

                    TotalRemaining = totalRemaining,

                    Courses = courseFees
                });
            }
            catch (Exception ex)
            {
                return StatusCode(500, new
                {
                    message = "An error occurred while getting student fee.",
                    error = ex.Message
                });
            }
        }

        [Authorize]
        [HttpPut("edit-profile")]
        public async Task<IActionResult> EditStudentProfile([FromBody] EditStudentProfileDTO dto)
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
                // 3. FIND STUDENT
                // =========================================

                var student = await db.Students
                    .Include(s => s.User)
                    .FirstOrDefaultAsync(s => s.UserId == userId);

                if (student == null)
                {
                    return NotFound(new
                    {
                        message = "Student not found"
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

                student.User.FullName = dto.FullName.Trim();
                student.User.Phone = dto.Phone.Trim();

                if (!string.IsNullOrWhiteSpace(dto.Cnic))
                {
                    student.User.Cnic = dto.Cnic.Trim();
                }

                // =========================================
                // 6. UPDATE STUDENT TABLE
                // =========================================

                student.Location = dto.Location;

                student.Latitude = dto.Latitude;
                student.Longitude = dto.Longitude;

                // =========================================
                // 7. SAVE CHANGES
                // =========================================

                await db.SaveChangesAsync();

                // =========================================
                // 8. RETURN UPDATED PROFILE
                // =========================================

                return Ok(new
                {
                    message = "Profile updated successfully",

                    student_id = student.StudentId,
                    full_name = student.User.FullName,
                    email = student.User.Email,
                    cnic = student.User.Cnic,
                    phone = student.User.Phone,
                    location = student.Location,
                    latitude = student.Latitude,
                    longitude = student.Longitude
                });
            }
            catch (Exception ex)
            {
                Console.WriteLine("EDIT STUDENT PROFILE ERROR: " + ex.Message);

                return StatusCode(500, new
                {
                    message = "Internal server error",
                    error = ex.Message
                });
            }
        }



        // =========================================================
        // STUDENT SEND PAYMENT
        // Only students with FeeResponsibility = ByMe
        //
        // The SAME existing route accepts TWO content types:
        //   1. application/json   -> legacy { feeId, amount }
        //   2. multipart/form-data -> feeId + amount + screenshot
        //      (+ optional transactionReference)
        //
        // Rules enforced:
        //   - amount > 0
        //   - amount <= outstanding (ACCEPTED payments only)
        //   - no duplicate submission while a payment is pending
        //   - initial payment_status = 'Pending'
        //     (Pending Tutor Verification)
        // =========================================================

        // =====================================================
        // PING - tiny anonymous connectivity check.
        // The app calls GET /api/Student/ping when a payment
        // upload fails with "Network Error" to tell apart
        // "backend not reachable" from "upload failed".
        // Open http://<pc-ip>:5000/api/Student/ping in the
        // phone browser to test the network independently.
        // =====================================================
        [AllowAnonymous]
        [HttpGet("ping")]
        public IActionResult Ping()
        {
            return Ok(new
            {
                message = "pong",
                serverTime = DateTime.Now,
                machine = Environment.MachineName
            });
        }


        [Authorize]
        [HttpPost("student-send-payment")]
        public async Task<IActionResult> SendStudentPayment()
        {
            try
            {
                // NOTE: MVC cannot bind an HttpRequest action
                // parameter - HttpRequest is abstract, so
                // ComplexObjectModelBinder fails with
                // "Could not create an instance of type
                // Microsoft.AspNetCore.Http.HttpRequest".
                // Take the request from the current context.
                var request = HttpContext.Request;

                // =====================================================
                // 1. PARSE REQUEST (JSON or multipart/form-data)
                // =====================================================

                int feeId = 0;
                decimal amount = 0;
                string? transactionReference = null;
                IFormFile? screenshot = null;

                if (request.HasFormContentType)
                {
                    var form = await request.ReadFormAsync();

                    int.TryParse(
                        form["feeId"].FirstOrDefault(),
                        out feeId);

                    decimal.TryParse(
                        form["amount"].FirstOrDefault(),
                        System.Globalization.NumberStyles.Number,
                        System.Globalization.CultureInfo.InvariantCulture,
                        out amount);

                    transactionReference =
                        form["transactionReference"].FirstOrDefault();

                    screenshot =
                        form.Files.GetFile("screenshot") ??
                        form.Files.FirstOrDefault();
                }
                else
                {
                    PaymentRequestDto? model;

                    try
                    {
                        model = await request.ReadFromJsonAsync<PaymentRequestDto>();
                    }
                    catch (System.Text.Json.JsonException)
                    {
                        model = null;
                    }

                    if (model == null)
                        return BadRequest(new
                        {
                            message = "Request body is required."
                        });

                    feeId = model.FeeId;
                    amount = model.Amount;
                }


                // =====================================================
                // 2. JWT -> LOGGED-IN USER -> STUDENT (ByMe)
                // =====================================================

                var userIdClaim =
                    User.FindFirst(ClaimTypes.NameIdentifier)?.Value;

                if (string.IsNullOrEmpty(userIdClaim))
                {
                    return Unauthorized("User ID not found.");
                }

                int userId = int.Parse(userIdClaim);

                var student = db.Students
                    .FirstOrDefault(s =>
                        s.UserId == userId &&
                        s.FeeResponsibility == "ByMe");

                if (student == null)
                {
                    return Unauthorized(
                        "Student not found or Fee Responsibility is not ByMe."
                    );
                }


                // =====================================================
                // 3. AUTHORIZATION: fee must belong to this student
                // =====================================================

                var fee = db.StudentCourseFees
                    .FirstOrDefault(x =>
                        x.FeeId == feeId &&
                        x.StudentId == student.StudentId);

                if (fee == null)
                {
                    return NotFound("Fee not found for this student.");
                }


                // =====================================================
                // 4. VALIDATE AMOUNT (> 0)
                // =====================================================

                if (decimal.Round(amount, 2) != amount)
                    return BadRequest("Amount can have at most two decimal places.");

                if (amount <= 0)
                {
                    return BadRequest("Invalid Amount.");
                }


                // =====================================================
                // 5. OUTSTANDING = total fee - ACCEPTED payments only
                //    (rejected / pending payments do not reduce it)
                // =====================================================

                var received = db.Payments
                    .Where(x =>
                        x.FeeId == feeId &&
                        (x.PaymentStatus == "Accepted" ||
                         x.TutorStatus == "Received"))
                    .Sum(x => (decimal?)x.Amount) ?? 0;

                var remaining = fee.TotalFee - received;

                if (amount > remaining)
                {
                    return BadRequest(
                        "Amount exceeds remaining balance."
                    );
                }


                // =====================================================
                // 6. DUPLICATE PREVENTION
                //    Only one submission may await verification per fee.
                //    (Rejected payments never block a resubmission.)
                // =====================================================

                if (db.Payments.Any(x =>
                        x.FeeId == feeId &&
                        x.PaymentStatus == "Pending" &&
                        x.TutorStatus == "Pending"))
                {
                    return Conflict(new
                    {
                        message = "A payment for this course is already awaiting tutor verification. Please wait until the tutor accepts or rejects it."
                    });
                }


                // =====================================================
                // 7. SCREENSHOT PROOF (required on the new
                //    multipart flow; legacy JSON stays compatible)
                // =====================================================

                string? proofPath = null;

                if (request.HasFormContentType)
                {
                    if (screenshot == null || screenshot.Length == 0)
                    {
                        return BadRequest(
                            "Payment screenshot is required."
                        );
                    }

                    proofPath = await SavePaymentProofAsync(
                        screenshot, feeId, userId);

                    if (proofPath == null)
                    {
                        return BadRequest(
                            "Invalid screenshot. Allowed types: .jpg, .jpeg, .png, .webp."
                        );
                    }
                }


                // =====================================================
                // 8. SNAPSHOT OF TUTOR'S BANK ACCOUNT
                //    (so history shows where the money was sent even
                //     if the tutor changes accounts later)
                // =====================================================

                var tutorAccount = db.TutorPaymentAccounts
                    .FirstOrDefault(a =>
                        a.TutorId == fee.TutorId &&
                        a.IsActive);

                // Same-user fallback: Tutor.user_id has no UNIQUE
                // constraint, so the course tutor and the account can
                // sit on two different Tutor rows of the SAME user.
                if (tutorAccount == null)
                {
                    var feeTutorUserId = await db.Tutors
                        .AsNoTracking()
                        .Where(t => t.TutorId == fee.TutorId)
                        .Select(t => t.UserId)
                        .FirstOrDefaultAsync();

                    if (feeTutorUserId != null)
                    {
                        tutorAccount = await (
                            from a in db.TutorPaymentAccounts

                            join t in db.Tutors
                                on a.TutorId equals t.TutorId

                            where a.IsActive &&
                                  t.UserId == feeTutorUserId

                            select a
                        ).FirstOrDefaultAsync();
                    }
                }


                // =====================================================
                // 9. CREATE PAYMENT - initial status Pending Tutor
                //    Verification
                // =====================================================

                var payment = new Payment
                {
                    FeeId = feeId,

                    Amount = amount,

                    PaymentType = amount == remaining
                        ? "Full"
                        : "Partial",

                    PaymentDate = DateTime.Now,

                    // Student sent the payment proof
                    ParentStatus = "Sent",

                    // Tutor has not verified it yet
                    TutorStatus = "Pending",

                    // Pending Tutor Verification
                    PaymentStatus = "Pending",

                    SubmittedByUserId = userId,

                    TransactionReference =
                        string.IsNullOrWhiteSpace(transactionReference)
                            ? null
                            : transactionReference.Trim(),

                    PaymentProofPath = proofPath,

                    AccountId = tutorAccount?.AccountId,

                    PaidToBankName = tutorAccount?.BankName,

                    PaidToAccountHolder =
                        tutorAccount?.AccountHolderName,

                    PaidToAccountNumber =
                        tutorAccount?.AccountNumber
                };


                // =====================================================
                // 10. SAVE INSIDE A TRANSACTION
                // =====================================================

                // Re-check inside a serializable transaction so two simultaneous
                // submissions cannot both insert a pending payment.
                await using (var transaction =
                    await db.Database.BeginTransactionAsync(System.Data.IsolationLevel.Serializable))
                {
                    if (await db.Payments.AnyAsync(x =>
                            x.FeeId == feeId &&
                            x.PaymentStatus == "Pending" &&
                            x.TutorStatus == "Pending"))
                    {
                        return Conflict(new
                        {
                            message = "A payment for this course is already awaiting tutor verification."
                        });
                    }

                    db.Payments.Add(payment);
                    await db.SaveChangesAsync();
                    await transaction.CommitAsync();
                }


                // =====================================================
                // 11. IN-APP NOTIFICATION: tutor is notified that a
                //     payment submission is awaiting verification
                // =====================================================

                await _notificationService
                    .TryNotifyPaymentRecordedAsync(payment.PaymentId);


                // =====================================================
                // 12. SUCCESS RESPONSE
                // =====================================================

                return Ok(new
                {
                    Message = "Payment submitted for tutor verification.",

                    PaymentId = payment.PaymentId,

                    FeeId = feeId,

                    Amount = amount,

                    PaymentType = payment.PaymentType,

                    PaymentStatus = payment.PaymentStatus,

                    RemainingAfterPayment = remaining - amount
                });
            }
            catch (Exception ex)
            {
                return StatusCode(500, new
                {
                    message = "An error occurred while sending payment.",
                    error = ex.Message
                });
            }
        }


        // =========================================================
        // SAVE PAYMENT SCREENSHOT PROOF (wwwroot/PaymentProofs)
        // Served as a static file: {origin}/PaymentProofs/xxx.jpg
        // =========================================================
        private async Task<string?> SavePaymentProofAsync(
            IFormFile file,
            int feeId,
            int userId)
        {
            if (file == null || file.Length == 0)
            {
                return null;
            }

            var allowedExtensions =
                new HashSet<string>(
                    StringComparer.OrdinalIgnoreCase)
                {
                    ".jpg",
                    ".jpeg",
                    ".png",
                    ".webp"
                };

            string extension =
                Path.GetExtension(file.FileName ?? string.Empty);

            // Some devices only send a MIME type - map it back.
            if (string.IsNullOrWhiteSpace(extension) &&
                !string.IsNullOrWhiteSpace(file.ContentType))
            {
                extension = file.ContentType switch
                {
                    "image/jpeg" => ".jpg",
                    "image/png" => ".png",
                    "image/webp" => ".webp",
                    _ => string.Empty
                };
            }

            if (string.IsNullOrWhiteSpace(extension) ||
                !allowedExtensions.Contains(extension))
            {
                return null;
            }

            string webRootPath = _environment.WebRootPath;

            if (string.IsNullOrWhiteSpace(webRootPath))
            {
                webRootPath =
                    Path.Combine(
                        Directory.GetCurrentDirectory(),
                        "wwwroot"
                    );
            }

            string folder =
                Path.Combine(webRootPath, "PaymentProofs");

            if (!Directory.Exists(folder))
            {
                Directory.CreateDirectory(folder);
            }

            string uniqueFileName =
                $"Payment_Fee_{feeId}" +
                $"_User_{userId}" +
                $"_{DateTime.UtcNow:yyyyMMddHHmmssfff}" +
                extension.ToLowerInvariant();

            string fullFilePath =
                Path.Combine(folder, uniqueFileName);

            await using (
                var stream = new FileStream(
                    fullFilePath,
                    FileMode.Create,
                    FileAccess.Write,
                    FileShare.None)
            )
            {
                await file.CopyToAsync(stream);
            }

            return "/PaymentProofs/" + uniqueFileName;
        }


        // =========================================================
        // STUDENT PAYMENT HISTORY + VERIFICATION STATUS
        // =========================================================
        [Authorize]
        [HttpGet("student-payment-history")]
        public IActionResult GetStudentPaymentHistory()
        {
            try
            {
                // =====================================================
                // 1. JWT -> STUDENT (ByMe)
                // =====================================================

                var userIdClaim =
                    User.FindFirst(ClaimTypes.NameIdentifier)?.Value;

                if (string.IsNullOrEmpty(userIdClaim))
                {
                    return Unauthorized("User ID not found.");
                }

                int userId = int.Parse(userIdClaim);

                var student = db.Students
                    .FirstOrDefault(s =>
                        s.UserId == userId &&
                        s.FeeResponsibility == "ByMe");

                if (student == null)
                {
                    return Unauthorized(
                        "Student not found or Fee Responsibility is not ByMe."
                    );
                }


                // =====================================================
                // 2. ALL PAYMENTS OF THIS STUDENT'S FEES
                // =====================================================

                var payments = (
                    from payment in db.Payments

                    join fee in db.StudentCourseFees
                        on payment.FeeId equals fee.FeeId

                    join course in db.Courses
                        on fee.CourseId equals course.CourseId

                    join tutor in db.Tutors
                        on fee.TutorId equals tutor.TutorId

                    join tutorUser in db.Users
                        on tutor.UserId equals tutorUser.UserId

                    where fee.StudentId == student.StudentId

                    orderby payment.PaymentDate descending

                    select new
                    {
                        payment.PaymentId,
                        payment.FeeId,
                        Course = course.CourseTitle,
                        Tutor = tutorUser.FullName,
                        payment.Amount,
                        payment.PaymentType,
                        payment.PaymentDate,
                        payment.PaymentStatus,
                        payment.TutorStatus,
                        payment.ParentStatus,
                        payment.PaymentProofPath,
                        payment.TransactionReference,
                        payment.RejectionReason,
                        payment.ReviewedAt
                    }
                ).ToList();


                // =====================================================
                // 3. TOTALS (accepted payments only)
                // =====================================================

                var feeIds = db.StudentCourseFees
                    .Where(f => f.StudentId == student.StudentId)
                    .Select(f => f.FeeId)
                    .ToList();

                decimal totalFee = db.StudentCourseFees
                    .Where(f => f.StudentId == student.StudentId)
                    .Sum(f => (decimal?)f.TotalFee) ?? 0;

                decimal totalPaid = db.Payments
                    .Where(p =>
                        p.FeeId != null &&
                        feeIds.Contains(p.FeeId.Value) &&
                        (p.PaymentStatus == "Accepted" ||
                         p.TutorStatus == "Received"))
                    .Sum(p => (decimal?)p.Amount) ?? 0;


                return Ok(new
                {
                    payments,
                    totalFee,
                    totalPaid,
                    totalRemaining = totalFee - totalPaid
                });
            }
            catch (Exception ex)
            {
                return StatusCode(500, new
                {
                    message = "An error occurred while loading payment history.",
                    error = ex.Message
                });
            }
        }

        // ============================================================
        // SEARCH ALL STUDENTS / SEARCH STUDENTS BY NAME
        // ============================================================
        [Authorize]
        [HttpGet("search-students")]
        public async Task<IActionResult> SearchStudents([FromQuery(Name = "name")] string? name = "")
        {
            try
            {
                // ============================================================
                // STEP 1: VERIFY LOGGED-IN USER
                // ============================================================

                var userIdClaim =
                    User.FindFirst(ClaimTypes.NameIdentifier)?.Value;

                if (string.IsNullOrWhiteSpace(userIdClaim))
                {
                    return Unauthorized(new
                    {
                        message = "User is not authenticated."
                    });
                }

                if (!int.TryParse(userIdClaim, out int userId))
                {
                    return Unauthorized(new
                    {
                        message = "Invalid user ID."
                    });
                }

                // ============================================================
                // STEP 2: GET LOGGED-IN STUDENT
                // ============================================================

                var student = await db.Students
                    .FirstOrDefaultAsync(s => s.UserId == userId);

                if (student == null)
                {
                    return NotFound(new
                    {
                        message = "Student profile not found."
                    });
                }

                // ============================================================
                // STEP 3: CLEAN SEARCH NAME
                // ============================================================

                name = (name ?? string.Empty).Trim();

                // ============================================================
                // STEP 4: GET OTHER STUDENTS
                // ============================================================

                var studentsQuery =
                    from s in db.Students
                    join u in db.Users
                        on s.UserId equals u.UserId
                    where
                        s.StudentId != student.StudentId &&
                        u.Role == "Student"
                    select new
                    {
                        studentId = s.StudentId,
                        userId = u.UserId,
                        fullName = u.FullName,
                        email = u.Email
                    };

                // ============================================================
                // STEP 5: APPLY SEARCH ONLY WHEN NAME IS PROVIDED
                // ============================================================

                if (!string.IsNullOrWhiteSpace(name))
                {
                    studentsQuery = studentsQuery.Where(x =>
                        x.fullName != null &&
                        x.fullName.Contains(name));
                }

                // ============================================================
                // STEP 6: GET STUDENTS
                // ============================================================

                var students = await studentsQuery
                    .OrderBy(x => x.fullName)
                    .ToListAsync();

                // ============================================================
                // STEP 7: GET FRIENDSHIP RECORDS
                // ============================================================

                var friendshipRecords = await db.StudentFriends
                    .Where(f =>
                        f.StudentId == student.StudentId ||
                        f.FriendStudentId == student.StudentId)
                    .ToListAsync();

                // ============================================================
                // STEP 8: ADD FRIENDSHIP STATUS
                // ============================================================

                var result = students.Select(s =>
                {
                    // --------------------------------------------------------
                    // Find relationship between current student and target
                    // --------------------------------------------------------

                    var friendship = friendshipRecords
                        .Where(f =>
                            (
                                f.StudentId == student.StudentId &&
                                f.FriendStudentId == s.studentId
                            )
                            ||
                            (
                                f.StudentId == s.studentId &&
                                f.FriendStudentId == student.StudentId
                            )
                        )
                        .OrderByDescending(f => f.FriendshipId)
                        .FirstOrDefault();

                    // --------------------------------------------------------
                    // Default values
                    // --------------------------------------------------------

                    string relationshipStatus = "None";

                    bool friendRequestSent = false;

                    bool friendRequestReceived = false;

                    // --------------------------------------------------------
                    // Check friendship
                    // --------------------------------------------------------

                    if (friendship != null)
                    {
                        // ----------------------------------------------------
                        // ACCEPTED
                        // ----------------------------------------------------

                        if (friendship.Status == "Accepted")
                        {
                            relationshipStatus = "Accepted";
                        }

                        // ----------------------------------------------------
                        // PENDING
                        // ----------------------------------------------------

                        else if (friendship.Status == "Pending")
                        {
                            // Current student sent request
                            if (friendship.StudentId == student.StudentId)
                            {
                                relationshipStatus = "PendingSent";
                                friendRequestSent = true;
                            }

                            // Other student sent request
                            else
                            {
                                relationshipStatus = "PendingReceived";
                                friendRequestReceived = true;
                            }
                        }

                        // ----------------------------------------------------
                        // REJECTED
                        // ----------------------------------------------------

                        else if (friendship.Status == "Rejected")
                        {
                            relationshipStatus = "Rejected";
                        }

                        // ----------------------------------------------------
                        // BLOCKED
                        // ----------------------------------------------------

                        else if (friendship.Status == "Blocked")
                        {
                            relationshipStatus = "Blocked";
                        }
                    }

                    // --------------------------------------------------------
                    // Return student
                    // --------------------------------------------------------

                    return new
                    {
                        studentId = s.studentId,
                        userId = s.userId,
                        fullName = s.fullName,
                        email = s.email,

                        relationshipStatus = relationshipStatus,

                        friendRequestSent = friendRequestSent,

                        friendRequestReceived = friendRequestReceived
                    };
                }).ToList();

                // ============================================================
                // STEP 9: RETURN RESPONSE
                // ============================================================

                return Ok(new
                {
                    search = name,
                    totalStudents = result.Count,
                    students = result
                });
            }
            catch (Exception ex)
            {
                // ============================================================
                // ERROR
                // ============================================================

                return StatusCode(500, new
                {
                    message = "An error occurred while searching students.",
                    error = ex.Message
                });
            }
        }

        // ============================================================
        // ADD FRIEND
        // ============================================================
        [Authorize]
        [HttpPost("add-friend")]
        public async Task<IActionResult> AddFriend([FromBody] AddFriendRequest? model)
        {
            try
            {
                // ============================================================
                // STEP 1: VERIFY LOGGED-IN USER
                // ============================================================

                var userIdClaim =
                    User.FindFirst(ClaimTypes.NameIdentifier)?.Value;

                if (string.IsNullOrWhiteSpace(userIdClaim))
                {
                    return Unauthorized(new
                    {
                        message = "User is not authenticated."
                    });
                }

                if (!int.TryParse(userIdClaim, out int userId))
                {
                    return Unauthorized(new
                    {
                        message = "Invalid user ID."
                    });
                }

                // ============================================================
                // STEP 2: GET CURRENT STUDENT
                // ============================================================

                var student = await db.Students
                    .FirstOrDefaultAsync(s => s.UserId == userId);

                if (student == null)
                {
                    return NotFound(new
                    {
                        message = "Student profile not found."
                    });
                }

                // ============================================================
                // STEP 3: VALIDATE REQUEST
                // ============================================================

                if (model == null || model.FriendStudentId <= 0)
                {
                    return BadRequest(new
                    {
                        message = "Please provide a valid friend student ID."
                    });
                }

                // ============================================================
                // STEP 4: PREVENT ADDING YOURSELF
                // ============================================================

                if (student.StudentId == model.FriendStudentId)
                {
                    return BadRequest(new
                    {
                        message = "You cannot add yourself as a friend."
                    });
                }

                // ============================================================
                // STEP 5: FIND TARGET STUDENT
                // ============================================================

                var friendStudent = await (
                    from s in db.Students
                    join u in db.Users
                        on s.UserId equals u.UserId

                    where
                        s.StudentId == model.FriendStudentId &&
                        u.Role == "Student"

                    select new
                    {
                        studentId = s.StudentId,
                        userId = u.UserId,
                        fullName = u.FullName
                    }
                ).FirstOrDefaultAsync();

                if (friendStudent == null)
                {
                    return NotFound(new
                    {
                        message = "Student not found."
                    });
                }

                // ============================================================
                // STEP 6: CHECK EXISTING FRIENDSHIP
                // ============================================================

                var existingFriendship = await db.StudentFriends
                    .Where(f =>
                        (
                            f.StudentId == student.StudentId &&
                            f.FriendStudentId == model.FriendStudentId
                        )
                        ||
                        (
                            f.StudentId == model.FriendStudentId &&
                            f.FriendStudentId == student.StudentId
                        )
                    )
                    .OrderByDescending(f => f.FriendshipId)
                    .FirstOrDefaultAsync();

                // ============================================================
                // STEP 7: HANDLE EXISTING FRIENDSHIP
                // ============================================================

                if (existingFriendship != null)
                {
                    // --------------------------------------------------------
                    // ALREADY FRIENDS
                    // --------------------------------------------------------

                    if (existingFriendship.Status == "Accepted")
                    {
                        return BadRequest(new
                        {
                            message =
                                "You are already friends with this student.",

                            status = "Accepted"
                        });
                    }

                    // --------------------------------------------------------
                    // PENDING
                    // --------------------------------------------------------

                    if (existingFriendship.Status == "Pending")
                    {
                        // Current student already sent request
                        if (existingFriendship.StudentId ==
                            student.StudentId)
                        {
                            return BadRequest(new
                            {
                                message =
                                    "Friend request already sent.",

                                status = "PendingSent",

                                friendshipId =
                                    existingFriendship.FriendshipId
                            });
                        }

                        // Other student sent request
                        return BadRequest(new
                        {
                            message =
                                "This student has already sent you a friend request. Please accept or reject it.",

                            status = "PendingReceived",

                            friendshipId =
                                existingFriendship.FriendshipId
                        });
                    }

                    // --------------------------------------------------------
                    // BLOCKED
                    // --------------------------------------------------------

                    if (existingFriendship.Status == "Blocked")
                    {
                        return BadRequest(new
                        {
                            message =
                                "This friendship is blocked.",

                            status = "Blocked"
                        });
                    }

                    // --------------------------------------------------------
                    // REJECTED
                    // --------------------------------------------------------
                    //
                    // Allow sending a new request.
                    // --------------------------------------------------------

                    if (existingFriendship.Status == "Rejected")
                    {
                        existingFriendship.StudentId =
                            student.StudentId;

                        existingFriendship.FriendStudentId =
                            model.FriendStudentId;

                        existingFriendship.Status =
                            "Pending";

                        existingFriendship.RequestedDate =
                            DateTime.Now;

                        existingFriendship.AcceptedDate =
                            null;

                        await db.SaveChangesAsync();

                        return Ok(new
                        {
                            message =
                                "Friend request sent successfully.",

                            friendshipId =
                                existingFriendship.FriendshipId,

                            status = "Pending",

                            friendStudentId =
                                friendStudent.studentId,

                            friendName =
                                friendStudent.fullName
                        });
                    }
                }

                // ============================================================
                // STEP 8: CREATE NEW FRIEND REQUEST
                // ============================================================

                var friendship = new StudentFriend
                {
                    StudentId =
                        student.StudentId,

                    FriendStudentId =
                        model.FriendStudentId,

                    Status =
                        "Pending",

                    RequestedDate =
                        DateTime.Now
                };

                db.StudentFriends.Add(friendship);

                await db.SaveChangesAsync();

                // ============================================================
                // STEP 9: RETURN SUCCESS
                // ============================================================

                return Ok(new
                {
                    message =
                        "Friend request sent successfully.",

                    friendshipId =
                        friendship.FriendshipId,

                    status =
                        friendship.Status,

                    friendStudentId =
                        friendStudent.studentId,

                    friendName =
                        friendStudent.fullName
                });
            }
            catch (Exception ex)
            {
                return StatusCode(500, new
                {
                    message =
                        "An error occurred while adding friend.",

                    error =
                        ex.Message
                });
            }
        }

        [Authorize]
        [HttpGet("friend-requests")]
        public async Task<IActionResult> GetFriendRequests()
        {
            try
            {
                // ============================================================
                // STEP 1: VERIFY LOGGED-IN USER
                // ============================================================

                var userIdClaim = User.FindFirst(ClaimTypes.NameIdentifier)?.Value;

                if (string.IsNullOrEmpty(userIdClaim))
                {
                    return Unauthorized(new
                    {
                        message = "User is not authenticated."
                    });
                }

                if (!int.TryParse(userIdClaim, out int userId))
                {
                    return Unauthorized(new
                    {
                        message = "Invalid user ID."
                    });
                }

                // ============================================================
                // STEP 2: GET LOGGED-IN STUDENT
                // ============================================================

                var student = await db.Students
                    .FirstOrDefaultAsync(s => s.UserId == userId);

                if (student == null)
                {
                    return NotFound(new
                    {
                        message = "Student profile not found."
                    });
                }

                // ============================================================
                // STEP 3: GET PENDING FRIEND REQUESTS
                // ============================================================
                //
                // friendStudentId = logged-in student
                //
                // studentId = student who sent the request
                //
                // Example:
                //
                // Ahmed -> Maryam
                //
                // student_id       = Ahmed
                // friend_student_id = Maryam
                //
                // If Maryam is logged in, this request will be returned.
                // ============================================================

                var requests = await (
                    from f in db.StudentFriends

                    join sender in db.Students
                        on f.StudentId equals sender.StudentId

                    join senderUser in db.Users
                        on sender.UserId equals senderUser.UserId

                    where f.FriendStudentId == student.StudentId
                          && f.Status == "Pending"

                    orderby f.RequestedDate descending

                    select new
                    {
                        friendshipId = f.FriendshipId,

                        senderStudentId = sender.StudentId,

                        senderUserId = senderUser.UserId,

                        senderName = senderUser.FullName,

                        senderEmail = senderUser.Email,

                        status = f.Status,

                        requestedDate = f.RequestedDate
                    }
                ).ToListAsync();

                // ============================================================
                // STEP 4: RETURN RESPONSE
                // ============================================================

                return Ok(new
                {
                    totalRequests = requests.Count,
                    requests = requests
                });
            }
            catch (Exception ex)
            {
                return StatusCode(500, new
                {
                    message = "An error occurred while getting friend requests.",
                    error = ex.Message
                });
            }
        }

        [Authorize]
        [HttpPost("accept-friend-request")]
        public async Task<IActionResult> AcceptFriendRequest([FromBody] FriendRequestActionRequest model)
        {
            try
            {
                // ============================================================
                // STEP 1: VERIFY LOGGED-IN USER
                // ============================================================

                var userIdClaim = User.FindFirst(ClaimTypes.NameIdentifier)?.Value;

                if (string.IsNullOrEmpty(userIdClaim))
                {
                    return Unauthorized(new
                    {
                        message = "User is not authenticated."
                    });
                }

                if (!int.TryParse(userIdClaim, out int userId))
                {
                    return Unauthorized(new
                    {
                        message = "Invalid user ID."
                    });
                }

                // ============================================================
                // STEP 2: GET LOGGED-IN STUDENT
                // ============================================================

                var student = await db.Students
                    .FirstOrDefaultAsync(s => s.UserId == userId);

                if (student == null)
                {
                    return NotFound(new
                    {
                        message = "Student profile not found."
                    });
                }

                // ============================================================
                // STEP 3: VALIDATE REQUEST
                // ============================================================

                if (model == null || model.FriendshipId <= 0)
                {
                    return BadRequest(new
                    {
                        message = "Please provide a valid friendship ID."
                    });
                }

                // ============================================================
                // STEP 4: FIND FRIEND REQUEST
                // ============================================================
                //
                // IMPORTANT:
                //
                // friend_student_id MUST be the logged-in student.
                //
                // This prevents Student A from accepting Student B's
                // friend request that was actually sent to Student C.
                // ============================================================

                var friendship = await db.StudentFriends
                    .FirstOrDefaultAsync(f =>
                        f.FriendshipId == model.FriendshipId &&
                        f.FriendStudentId == student.StudentId &&
                        f.Status == "Pending"
                    );

                if (friendship == null)
                {
                    return NotFound(new
                    {
                        message = "Pending friend request not found."
                    });
                }

                // ============================================================
                // STEP 5: ACCEPT REQUEST
                // ============================================================

                friendship.Status = "Accepted";
                friendship.AcceptedDate = DateTime.Now;

                await db.SaveChangesAsync();

                // ============================================================
                // STEP 6: GET FRIEND NAME
                // ============================================================

                var senderStudent = await (
                    from s in db.Students
                    join u in db.Users
                        on s.UserId equals u.UserId
                    where s.StudentId == friendship.StudentId
                    select new
                    {
                        studentId = s.StudentId,
                        fullName = u.FullName
                    }
                ).FirstOrDefaultAsync();

                // ============================================================
                // STEP 7: RETURN SUCCESS
                // ============================================================

                return Ok(new
                {
                    message = "Friend request accepted successfully.",
                    friendshipId = friendship.FriendshipId,
                    status = friendship.Status,
                    friendStudentId = friendship.StudentId,
                    friendName = senderStudent?.fullName
                });
            }
            catch (Exception ex)
            {
                return StatusCode(500, new
                {
                    message = "An error occurred while accepting friend request.",
                    error = ex.Message
                });
            }
        }

        [Authorize]
        [HttpPost("reject-friend-request")]
        public async Task<IActionResult> RejectFriendRequest([FromBody] FriendRequestActionRequest model)
        {
            try
            {
                // ============================================================
                // STEP 1: VERIFY LOGGED-IN USER
                // ============================================================

                var userIdClaim = User.FindFirst(ClaimTypes.NameIdentifier)?.Value;

                if (string.IsNullOrEmpty(userIdClaim))
                {
                    return Unauthorized(new
                    {
                        message = "User is not authenticated."
                    });
                }

                if (!int.TryParse(userIdClaim, out int userId))
                {
                    return Unauthorized(new
                    {
                        message = "Invalid user ID."
                    });
                }

                // ============================================================
                // STEP 2: GET LOGGED-IN STUDENT
                // ============================================================

                var student = await db.Students
                    .FirstOrDefaultAsync(s => s.UserId == userId);

                if (student == null)
                {
                    return NotFound(new
                    {
                        message = "Student profile not found."
                    });
                }

                // ============================================================
                // STEP 3: VALIDATE REQUEST
                // ============================================================

                if (model == null || model.FriendshipId <= 0)
                {
                    return BadRequest(new
                    {
                        message = "Please provide a valid friendship ID."
                    });
                }

                // ============================================================
                // STEP 4: FIND PENDING REQUEST
                // ============================================================

                var friendship = await db.StudentFriends
                    .FirstOrDefaultAsync(f =>
                        f.FriendshipId == model.FriendshipId &&
                        f.FriendStudentId == student.StudentId &&
                        f.Status == "Pending"
                    );

                if (friendship == null)
                {
                    return NotFound(new
                    {
                        message = "Pending friend request not found."
                    });
                }

                // ============================================================
                // STEP 5: REJECT REQUEST
                // ============================================================

                friendship.Status = "Rejected";

                await db.SaveChangesAsync();

                // ============================================================
                // STEP 6: RETURN SUCCESS
                // ============================================================

                return Ok(new
                {
                    message = "Friend request rejected successfully.",
                    friendshipId = friendship.FriendshipId,
                    status = friendship.Status
                });
            }
            catch (Exception ex)
            {
                return StatusCode(500, new
                {
                    message = "An error occurred while rejecting friend request.",
                    error = ex.Message
                });
            }
        }

        [Authorize]
        [HttpGet("all-friends")]
        public async Task<IActionResult> GetAllFriends()
        {
            try
            {
                // ============================================================
                // STEP 1: GET LOGGED-IN USER ID
                // ============================================================

                var userIdClaim = User.FindFirst(ClaimTypes.NameIdentifier)?.Value;

                if (string.IsNullOrEmpty(userIdClaim))
                {
                    return Unauthorized(new
                    {
                        success = false,
                        message = "User ID not found in token."
                    });
                }

                if (!int.TryParse(userIdClaim, out int userId))
                {
                    return Unauthorized(new
                    {
                        success = false,
                        message = "Invalid User ID."
                    });
                }


                // ============================================================
                // STEP 2: FIND LOGGED-IN STUDENT
                // ============================================================

                var student = await db.Students
                    .FirstOrDefaultAsync(s => s.UserId == userId);

                if (student == null)
                {
                    return NotFound(new
                    {
                        success = false,
                        message = "Student profile not found."
                    });
                }


                // ============================================================
                // STEP 3: GET ACCEPTED FRIENDS
                // ============================================================

                var friends = await (
                    from friendship in db.StudentFriends

                    let friendStudentId =
                        friendship.StudentId == student.StudentId
                            ? friendship.FriendStudentId
                            : friendship.StudentId

                    join friendStudent in db.Students
                        on friendStudentId equals friendStudent.StudentId

                    join friendUser in db.Users
                        on friendStudent.UserId equals friendUser.UserId

                    where
                        friendship.Status == "Accepted"
                        &&
                        (
                            friendship.StudentId == student.StudentId
                            ||
                            friendship.FriendStudentId == student.StudentId
                        )

                    orderby friendUser.FullName

                    select new
                    {
                        friendshipId = friendship.FriendshipId,

                        friendStudentId = friendStudent.StudentId,

                        friendUserId = friendUser.UserId,

                        friendName = friendUser.FullName,

                        friendEmail = friendUser.Email,

                        friendPhone = friendUser.Phone,

                        friendshipStatus = friendship.Status,

                        requestedDate = friendship.RequestedDate,

                        acceptedDate = friendship.AcceptedDate
                    }
                ).ToListAsync();


                // ============================================================
                // STEP 4: RETURN RESPONSE
                // ============================================================

                return Ok(new
                {
                    success = true,

                    message = "Friends retrieved successfully.",

                    totalFriends = friends.Count,

                    friends = friends
                });
            }
            catch (Exception ex)
            {
                return StatusCode(500, new
                {
                    success = false,

                    message = "An error occurred while getting friends.",

                    error = ex.Message
                });
            }
        }

        // GET: /api/Student/non-visiting-group-tutors
        // Dropdown 1: Tutors this student can create a group with.
        [HttpGet("non-visiting-group-tutors")]
        public async Task<IActionResult> GetNonVisitingGroupTutors()
        {
            var userIdClaim = User.FindFirst(
                System.Security.Claims.ClaimTypes.NameIdentifier)?.Value;

            if (!int.TryParse(userIdClaim, out int userId))
                return Unauthorized(new { message = "Invalid login." });

            var student = await db.Students
                .FirstOrDefaultAsync(s => s.UserId == userId);

            if (student == null)
                return NotFound(new { message = "Student not found." });

            var tutors = await db.Tutors
                .Where(t =>
                    t.TeachingMode == "Non-Visiting" &&
                    (t.Status == "Approved" || t.Status == "Active") &&

                    // The logged-in student must have an accepted request
                    // for at least one course with this tutor.
                    db.Requests.Any(r =>
                        r.StudentId == student.StudentId &&
                        r.TutorId == t.TutorId &&
                        r.Status == "Accepted") &&

                    // Tutor must have at least one course assigned.
                    db.TutorCourses.Any(tc =>
                        tc.TutorId == t.TutorId))
                .Select(t => new
                {
                    tutorId = t.TutorId,
                    tutorName = db.Users
                        .Where(u => u.UserId == t.UserId)
                        .Select(u => u.FullName)
                        .FirstOrDefault()
                })
                .OrderBy(t => t.tutorName)
                .ToListAsync();

            return Ok(new
            {
                totalTutors = tutors.Count,
                tutors
            });
        }


        // GET: /api/Student/non-visiting-group-tutor-courses?tutorId=1
        // Dropdown 2: Courses this student studies with the selected tutor.
        [HttpGet("non-visiting-group-tutor-courses")]
        public async Task<IActionResult> GetNonVisitingGroupTutorCourses([FromQuery] int tutorId)
        {
            var userIdClaim = User.FindFirst(
                System.Security.Claims.ClaimTypes.NameIdentifier)?.Value;

            if (!int.TryParse(userIdClaim, out int userId))
                return Unauthorized(new { message = "Invalid login." });

            if (tutorId <= 0)
                return BadRequest(new { message = "Select a valid tutor." });

            var student = await db.Students
                .FirstOrDefaultAsync(s => s.UserId == userId);

            if (student == null)
                return NotFound(new { message = "Student not found." });

            // Make sure the selected tutor is an approved Non-Visiting tutor.
            bool validTutor = await db.Tutors.AnyAsync(t =>
                t.TutorId == tutorId &&
                t.TeachingMode == "Non-Visiting" &&
                (t.Status == "Approved" || t.Status == "Active"));

            if (!validTutor)
            {
                return BadRequest(new
                {
                    message = "The selected tutor is not an approved Non-Visiting tutor."
                });
            }

            // Return only courses that:
            // 1. The tutor teaches.
            // 2. The logged-in student has an accepted request for with this tutor.
            var courses = await db.TutorCourses
                .Where(tc =>
                    tc.TutorId == tutorId &&
                    db.Requests.Any(r =>
                        r.StudentId == student.StudentId &&
                        r.TutorId == tutorId &&
                        r.CourseId == tc.CourseId &&
                        r.Status == "Accepted"))
                .Join(
                    db.Courses,
                    tc => tc.CourseId,
                    c => c.CourseId,
                    (tc, c) => new
                    {
                        courseId = c.CourseId,
                        courseTitle = c.CourseTitle
                    })
                .Distinct()
                .OrderBy(c => c.courseTitle)
                .ToListAsync();

            return Ok(new
            {
                tutorId,
                totalCourses = courses.Count,
                courses
            });
        }

        [HttpPost("create-study-group")]
        public async Task<IActionResult> CreateStudyGroup([FromBody] CreateStudyGroupDTO model)
        {
            var userIdClaim = User.FindFirst(
                System.Security.Claims.ClaimTypes.NameIdentifier)?.Value;

            if (!int.TryParse(userIdClaim, out int userId))
                return Unauthorized(new { message = "Invalid login." });

            if (model == null || string.IsNullOrWhiteSpace(model.GroupName))
                return BadRequest(new { message = "Group name is required." });

            if (model.TutorId <= 0 || model.CourseId <= 0)
                return BadRequest(new { message = "Select a valid tutor and course." });

            var student = await db.Students
                .FirstOrDefaultAsync(s => s.UserId == userId);

            if (student == null)
                return NotFound(new { message = "Student not found." });

            // The tutor must be an approved Non-Visiting tutor.
            var tutor = await db.Tutors.FirstOrDefaultAsync(t =>
                t.TutorId == model.TutorId &&
                t.TeachingMode == "Non-Visiting" &&
                (t.Status == "Approved" || t.Status == "Active"));

            if (tutor == null)
            {
                return BadRequest(new
                {
                    message = "Select an approved Non-Visiting tutor."
                });
            }

            // The selected tutor must teach this course.
            bool tutorTeachesCourse = await db.TutorCourses.AnyAsync(tc =>
                tc.TutorId == model.TutorId &&
                tc.CourseId == model.CourseId);

            if (!tutorTeachesCourse)
            {
                return BadRequest(new
                {
                    message = "The selected tutor does not teach this course."
                });
            }

            // The creator must be studying this course with this tutor.
            bool creatorIsEligible = await db.Requests.AnyAsync(r =>
                r.StudentId == student.StudentId &&
                r.TutorId == model.TutorId &&
                r.CourseId == model.CourseId &&
                r.Status == "Accepted");

            if (!creatorIsEligible)
            {
                return BadRequest(new
                {
                    message = "You must have an accepted request for this course with the selected tutor."
                });
            }

            // One group per creator, tutor and course.
            bool alreadyCreated = await db.StudyGroups.AnyAsync(g =>
                g.CreatedByStudentId == student.StudentId &&
                g.TutorId == model.TutorId &&
                g.CourseId == model.CourseId &&
                g.Status != "Cancelled");

            if (alreadyCreated)
            {
                return BadRequest(new
                {
                    message = "You have already created a group for this tutor and course."
                });
            }

            await using var transaction =
                await db.Database.BeginTransactionAsync();

            try
            {
                var group = new StudyGroup
                {
                    GroupName = model.GroupName.Trim(),
                    CreatedByStudentId = student.StudentId,
                    TutorId = model.TutorId,
                    CourseId = model.CourseId,
                    MaxStudents = 10,
                    Status = "Open",
                    CreatedDate = DateTime.Now
                };

                db.StudyGroups.Add(group);
                await db.SaveChangesAsync();

                // Automatically add the creator as member number 1.
                var member = new StudyGroupMember
                {
                    StudyGroupId = group.StudyGroupId,
                    StudentId = student.StudentId,
                    JoinedDate = DateTime.Now,
                    Status = "Active"
                };

                db.StudyGroupMembers.Add(member);
                await db.SaveChangesAsync();

                await transaction.CommitAsync();

                return Ok(new
                {
                    message = "Non-Visiting tutor study group created successfully.",
                    studyGroupId = group.StudyGroupId,
                    groupName = group.GroupName,
                    tutorId = group.TutorId,
                    courseId = group.CourseId,
                    totalMembers = 1,
                    maxStudents = group.MaxStudents,
                    remainingSlots = group.MaxStudents - 1,
                    status = group.Status
                });
            }
            catch
            {
                await transaction.RollbackAsync();
                throw;
            }
        }

        [HttpGet("eligible-group-students")]
        public async Task<IActionResult> GetEligibleGroupStudents([FromQuery] int tutorId, [FromQuery] int courseId, [FromQuery] int studyGroupId)
        {
            var userIdClaim = User.FindFirst(
                System.Security.Claims.ClaimTypes.NameIdentifier)?.Value;

            if (!int.TryParse(userIdClaim, out int userId))
                return Unauthorized(new { message = "Invalid login." });

            if (tutorId <= 0 || courseId <= 0 || studyGroupId <= 0)
                return BadRequest(new { message = "Valid IDs are required." });

            var currentStudent = await db.Students
                .FirstOrDefaultAsync(s => s.UserId == userId);

            if (currentStudent == null)
                return NotFound(new { message = "Student not found." });

            var group = await db.StudyGroups.FirstOrDefaultAsync(g =>
                g.StudyGroupId == studyGroupId &&
                g.TutorId == tutorId &&
                g.CourseId == courseId);

            if (group == null)
                return NotFound(new { message = "Study group not found." });

            if (group.CreatedByStudentId != currentStudent.StudentId)
                return StatusCode(403, new
                {
                    message = "Only the group creator can view eligible students."
                });

            bool validTutor = await db.Tutors.AnyAsync(t =>
                t.TutorId == group.TutorId &&
                t.TeachingMode == "Non-Visiting" &&
                t.Status == "Approved");

            if (!validTutor)
                return BadRequest(new
                {
                    message = "This group does not have an approved Non-Visiting tutor."
                });

            int maxStudents = Math.Min(group.MaxStudents, 10);

            int membersCount = await db.StudyGroupMembers.CountAsync(m =>
                m.StudyGroupId == group.StudyGroupId &&
                m.Status == "Active");

            int remainingSlots = Math.Max(0, maxStudents - membersCount);

            if (remainingSlots == 0 || group.Status != "Open")
            {
                return Ok(new
                {
                    studyGroupId,
                    tutorId,
                    courseId,
                    totalMembers = membersCount,
                    maxStudents,
                    remainingSlots = 0,
                    students = new object[0]
                });
            }

            var eligibleStudents = await db.Students
                .Where(s =>
                    s.StudentId != currentStudent.StudentId &&

                    // Student must have an accepted class request
                    // for this exact tutor and course.
                    db.Requests.Any(r =>
                        r.StudentId == s.StudentId &&
                        r.TutorId == group.TutorId &&
                        r.CourseId == group.CourseId &&
                        r.Status == "Accepted") &&

                    // Exclude active group members.
                    !db.StudyGroupMembers.Any(m =>
                        m.StudyGroupId == group.StudyGroupId &&
                        m.StudentId == s.StudentId &&
                        m.Status == "Active") &&

                    // Exclude students who already have an invitation.
                    !db.StudyGroupInvitations.Any(i =>
                        i.StudyGroupId == group.StudyGroupId &&
                        i.InvitedStudentId == s.StudentId &&
                        (i.Status == "Pending" || i.Status == "Accepted"))
                )
                .Select(s => new
                {
                    studentId = s.StudentId,
                    userId = s.UserId,
                    fullName = db.Users
                        .Where(u => u.UserId == s.UserId)
                        .Select(u => u.FullName)
                        .FirstOrDefault()
                })
                .OrderBy(s => s.fullName)
                .ToListAsync();

            return Ok(new
            {
                studyGroupId,
                tutorId,
                courseId,
                totalMembers = membersCount,
                maxStudents,
                remainingSlots,
                totalEligibleStudents = eligibleStudents.Count,
                students = eligibleStudents
            });
        }

        [HttpPost("add-study-group-member")]
        public async Task<IActionResult> AddStudyGroupMember([FromBody] AddStudyGroupMemberDTO model)
        {
            var userIdClaim = User.FindFirst(
                System.Security.Claims.ClaimTypes.NameIdentifier)?.Value;

            if (!int.TryParse(userIdClaim, out int userId))
                return Unauthorized(new { message = "Invalid login." });

            if (model == null ||
                model.StudyGroupId <= 0 ||
                model.StudentId <= 0)
            {
                return BadRequest(new
                {
                    message = "Valid study group and student IDs are required."
                });
            }

            var currentStudent = await db.Students
                .FirstOrDefaultAsync(s => s.UserId == userId);

            if (currentStudent == null)
                return NotFound(new { message = "Student not found." });

            var group = await db.StudyGroups
                .FirstOrDefaultAsync(g => g.StudyGroupId == model.StudyGroupId);

            if (group == null)
                return NotFound(new { message = "Study group not found." });

            if (group.CreatedByStudentId != currentStudent.StudentId)
                return StatusCode(403, new
                {
                    message = "Only the group creator can invite students."
                });

            if (group.Status != "Open")
                return BadRequest(new
                {
                    message = "This group is not open for new invitations."
                });

            if (model.StudentId == currentStudent.StudentId)
                return BadRequest(new
                {
                    message = "You cannot invite yourself."
                });

            bool validTutor = await db.Tutors.AnyAsync(t =>
                t.TutorId == group.TutorId &&
                t.TeachingMode == "Non-Visiting" &&
                t.Status == "Approved");

            if (!validTutor)
                return BadRequest(new
                {
                    message = "Only approved Non-Visiting tutors are allowed."
                });

            var selectedStudent = await db.Students
                .FirstOrDefaultAsync(s => s.StudentId == model.StudentId);

            if (selectedStudent == null)
                return NotFound(new { message = "Selected student not found." });

            // Verify accepted class request for the same tutor and course.
            bool eligible = await db.Requests.AnyAsync(r =>
                r.StudentId == selectedStudent.StudentId &&
                r.TutorId == group.TutorId &&
                r.CourseId == group.CourseId &&
                r.Status == "Accepted");

            if (!eligible)
                return BadRequest(new
                {
                    message = "This student is not studying this course with the selected tutor."
                });

            // Check whether student is already an active member.
            bool alreadyMember = await db.StudyGroupMembers.AnyAsync(m =>
                m.StudyGroupId == group.StudyGroupId &&
                m.StudentId == selectedStudent.StudentId &&
                m.Status == "Active");

            if (alreadyMember)
                return BadRequest(new
                {
                    message = "This student is already a group member."
                });

            // Check whether an invitation is already pending.
            bool pendingInvitation = await db.StudyGroupInvitations.AnyAsync(i =>
                i.StudyGroupId == group.StudyGroupId &&
                i.InvitedStudentId == selectedStudent.StudentId &&
                i.Status == "Pending");

            if (pendingInvitation)
                return BadRequest(new
                {
                    message = "An invitation has already been sent to this student."
                });

            // An accepted invitation should already correspond to membership.
            bool acceptedInvitation = await db.StudyGroupInvitations.AnyAsync(i =>
                i.StudyGroupId == group.StudyGroupId &&
                i.InvitedStudentId == selectedStudent.StudentId &&
                i.Status == "Accepted");

            if (acceptedInvitation)
                return BadRequest(new
                {
                    message = "This student has already accepted an invitation."
                });

            int memberCount = await db.StudyGroupMembers.CountAsync(m =>
                m.StudyGroupId == group.StudyGroupId &&
                m.Status == "Active");

            int maxStudents = Math.Min(group.MaxStudents, 10);

            if (memberCount >= maxStudents)
            {
                group.Status = "Full";
                await db.SaveChangesAsync();

                return BadRequest(new
                {
                    message = "Group is full. Maximum 10 active members allowed.",
                    totalMembers = memberCount,
                    maxStudents,
                    remainingSlots = 0
                });
            }

            // IMPORTANT:
            // Only insert into Study_Group_Invitation.
            // Do not insert into Study_Group_Member here.
            var invitation = new StudyGroupInvitation
            {
                StudyGroupId = group.StudyGroupId,
                InvitedStudentId = selectedStudent.StudentId,
                InvitedByStudentId = currentStudent.StudentId,
                InvitationDate = DateTime.Now,
                Status = "Pending"
            };

            db.StudyGroupInvitations.Add(invitation);

            await db.SaveChangesAsync();

            var inviterName = await db.Users
                .Where(u => u.UserId == currentStudent.UserId)
                .Select(u => u.FullName)
                .FirstOrDefaultAsync();

            return Ok(new
            {
                message = "Group invitation sent successfully. Waiting for student response.",

                invitationId = invitation.InvitationId,
                studyGroupId = group.StudyGroupId,
                groupName = group.GroupName,

                invitedStudentId = selectedStudent.StudentId,
                invitedStudentName = await db.Users
                    .Where(u => u.UserId == selectedStudent.UserId)
                    .Select(u => u.FullName)
                    .FirstOrDefaultAsync(),

                invitedByStudentId = currentStudent.StudentId,
                invitedByStudentName = inviterName,

                status = invitation.Status,

                totalMembers = memberCount,
                maxStudents,
                remainingSlots = maxStudents - memberCount
            });
        }

        // GET: /api/Student/my-group-invitations
        [HttpGet("my-group-invitations")]
        public async Task<IActionResult> GetMyGroupInvitations()
        {
            var userIdClaim = User.FindFirst(
                System.Security.Claims.ClaimTypes.NameIdentifier)?.Value;

            if (!int.TryParse(userIdClaim, out int userId))
                return Unauthorized(new { message = "Invalid login." });

            var student = await db.Students
                .FirstOrDefaultAsync(s => s.UserId == userId);

            if (student == null)
                return NotFound(new { message = "Student not found." });

            var invitations = await (
                from i in db.StudyGroupInvitations
                join g in db.StudyGroups
                    on i.StudyGroupId equals g.StudyGroupId
                join c in db.Courses
                    on g.CourseId equals c.CourseId
                join t in db.Tutors
                    on g.TutorId equals t.TutorId
                where i.InvitedStudentId == student.StudentId
                      && i.Status == "Pending"
                select new
                {
                    invitationId = i.InvitationId,

                    studyGroupId = g.StudyGroupId,
                    groupName = g.GroupName,

                    courseId = c.CourseId,
                    courseTitle = c.CourseTitle,

                    tutorId = t.TutorId,

                    tutorName = db.Users
                        .Where(u => u.UserId == t.UserId)
                        .Select(u => u.FullName)
                        .FirstOrDefault(),

                    invitedByStudentId = i.InvitedByStudentId,

                    invitedByStudentName = db.Users
                        .Where(u => u.UserId ==
                            db.Students
                                .Where(s => s.StudentId == i.InvitedByStudentId)
                                .Select(s => s.UserId)
                                .FirstOrDefault())
                        .Select(u => u.FullName)
                        .FirstOrDefault(),

                    invitationDate = i.InvitationDate,
                    invitationStatus = i.Status,
                    groupStatus = g.Status,
                    g.MaxStudents
                })
                .OrderByDescending(i => i.invitationDate)
                .ToListAsync();

            var result = new List<object>();

            foreach (var invitation in invitations)
            {
                int activeMembers = await db.StudyGroupMembers.CountAsync(m =>
                    m.StudyGroupId == invitation.studyGroupId &&
                    m.Status == "Active");

                result.Add(new
                {
                    invitation.invitationId,
                    invitation.studyGroupId,
                    invitation.groupName,
                    invitation.courseId,
                    invitation.courseTitle,
                    invitation.tutorId,
                    invitation.tutorName,
                    invitation.invitedByStudentId,
                    invitation.invitedByStudentName,
                    invitation.invitationDate,
                    invitation.invitationStatus,
                    totalMembers = activeMembers,
                    maxStudents = Math.Min(invitation.MaxStudents, 10)
                });
            }

            return Ok(new
            {
                totalInvitations = result.Count,
                invitations = result
            });
        }

        // POST: /api/Student/respond-group-invitation
        [HttpPost("respond-group-invitation")]
        public async Task<IActionResult> RespondGroupInvitation([FromBody] RespondGroupInvitationDTO model)
        {
            var userIdClaim = User.FindFirst(
                System.Security.Claims.ClaimTypes.NameIdentifier)?.Value;

            if (!int.TryParse(userIdClaim, out int userId))
                return Unauthorized(new { message = "Invalid login." });

            if (model == null || model.InvitationId <= 0)
                return BadRequest(new
                {
                    message = "A valid invitation ID is required."
                });

            if (string.IsNullOrWhiteSpace(model.Response))
                return BadRequest(new
                {
                    message = "Response is required. Choose Accept or Reject."
                });

            string response = model.Response.Trim();

            if (!response.Equals("Accept", StringComparison.OrdinalIgnoreCase) &&
                !response.Equals("Reject", StringComparison.OrdinalIgnoreCase))
            {
                return BadRequest(new
                {
                    message = "Invalid response. Only Accept or Reject is allowed."
                });
            }

            var student = await db.Students
                .FirstOrDefaultAsync(s => s.UserId == userId);

            if (student == null)
                return NotFound(new { message = "Student not found." });

            await using var transaction =
                await db.Database.BeginTransactionAsync(
                    System.Data.IsolationLevel.Serializable);

            try
            {
                var invitation = await db.StudyGroupInvitations
                    .FirstOrDefaultAsync(i =>
                        i.InvitationId == model.InvitationId);

                if (invitation == null)
                {
                    await transaction.RollbackAsync();

                    return NotFound(new
                    {
                        message = "Group invitation not found."
                    });
                }

                // Only the invited student can respond.
                if (invitation.InvitedStudentId != student.StudentId)
                {
                    await transaction.RollbackAsync();

                    return StatusCode(403, new
                    {
                        message = "You are not authorized to respond to this invitation."
                    });
                }

                if (invitation.Status != "Pending")
                {
                    await transaction.RollbackAsync();

                    return BadRequest(new
                    {
                        message = $"This invitation has already been {invitation.Status.ToLower()}."
                    });
                }

                var group = await db.StudyGroups
                    .FirstOrDefaultAsync(g =>
                        g.StudyGroupId == invitation.StudyGroupId);

                if (group == null)
                {
                    await transaction.RollbackAsync();

                    return NotFound(new
                    {
                        message = "Study group not found."
                    });
                }

                // =========================================
                // REJECT INVITATION
                // =========================================

                if (response.Equals("Reject", StringComparison.OrdinalIgnoreCase))
                {
                    invitation.Status = "Rejected";

                    await db.SaveChangesAsync();
                    await transaction.CommitAsync();

                    return Ok(new
                    {
                        message = "Group invitation rejected successfully.",

                        invitationId = invitation.InvitationId,
                        studyGroupId = group.StudyGroupId,
                        groupName = group.GroupName,

                        studentId = student.StudentId,
                        invitationStatus = invitation.Status,

                        isMember = false
                    });
                }

                // =========================================
                // ACCEPT INVITATION
                // =========================================

                if (group.Status != "Open")
                {
                    await transaction.RollbackAsync();

                    return BadRequest(new
                    {
                        message = "This study group is no longer open for new members.",
                        groupStatus = group.Status
                    });
                }

                // Verify the tutor is still approved and Non-Visiting.
                bool validTutor = await db.Tutors.AnyAsync(t =>
                    t.TutorId == group.TutorId &&
                    t.TeachingMode == "Non-Visiting" &&
                    t.Status == "Approved");

                if (!validTutor)
                {
                    await transaction.RollbackAsync();

                    return BadRequest(new
                    {
                        message = "The tutor associated with this group is no longer eligible."
                    });
                }

                // Verify that the invited student still has an accepted
                // class request for this exact tutor and course.
                bool eligible = await db.Requests.AnyAsync(r =>
                    r.StudentId == student.StudentId &&
                    r.TutorId == group.TutorId &&
                    r.CourseId == group.CourseId &&
                    r.Status == "Accepted");

                if (!eligible)
                {
                    await transaction.RollbackAsync();

                    return BadRequest(new
                    {
                        message = "You are no longer eligible for this group because you do not have an accepted class request for this tutor and course."
                    });
                }

                int maxStudents = Math.Min(group.MaxStudents, 10);

                int memberCount = await db.StudyGroupMembers.CountAsync(m =>
                    m.StudyGroupId == group.StudyGroupId &&
                    m.Status == "Active");

                if (memberCount >= maxStudents)
                {
                    group.Status = "Full";

                    await db.SaveChangesAsync();
                    await transaction.CommitAsync();

                    return BadRequest(new
                    {
                        message = "Sorry, this group is already full. Maximum 10 active members allowed.",

                        totalMembers = memberCount,
                        maxStudents,
                        remainingSlots = 0
                    });
                }

                // Check if a previous Left/Removed membership exists.
                var existingMember = await db.StudyGroupMembers
                    .FirstOrDefaultAsync(m =>
                        m.StudyGroupId == group.StudyGroupId &&
                        m.StudentId == student.StudentId);

                if (existingMember != null)
                {
                    if (existingMember.Status == "Active")
                    {
                        await transaction.RollbackAsync();

                        return BadRequest(new
                        {
                            message = "You are already an active member of this group."
                        });
                    }

                    // Reactivate an existing membership instead of
                    // inserting a duplicate record.
                    existingMember.Status = "Active";
                    existingMember.JoinedDate = DateTime.Now;
                }
                else
                {
                    // Only ACCEPTED invitations create group memberships.
                    var newMember = new StudyGroupMember
                    {
                        StudyGroupId = group.StudyGroupId,
                        StudentId = student.StudentId,
                        JoinedDate = DateTime.Now,
                        Status = "Active"
                    };

                    db.StudyGroupMembers.Add(newMember);
                }

                // Update invitation status.
                invitation.Status = "Accepted";

                int newMemberCount = memberCount + 1;

                // Update group status.
                group.Status = newMemberCount >= maxStudents
                    ? "Full"
                    : "Open";

                await db.SaveChangesAsync();
                await transaction.CommitAsync();

                return Ok(new
                {
                    message = "Congratulations! You have successfully joined the study group.",

                    invitationId = invitation.InvitationId,

                    studyGroupId = group.StudyGroupId,
                    groupName = group.GroupName,

                    studentId = student.StudentId,

                    invitationStatus = invitation.Status,

                    isMember = true,

                    totalMembers = newMemberCount,
                    maxStudents,
                    remainingSlots = Math.Max(0, maxStudents - newMemberCount),

                    groupStatus = group.Status
                });
            }
            catch
            {
                await transaction.RollbackAsync();
                throw;
            }
        }

        [HttpGet("my-study-groups")]
        public async Task<IActionResult> GetMyStudyGroups()
        {
            var userIdClaim = User.FindFirst(
                System.Security.Claims.ClaimTypes.NameIdentifier)?.Value;

            if (!int.TryParse(userIdClaim, out int userId))
                return Unauthorized(new { message = "Invalid login." });

            var student = await db.Students
                .FirstOrDefaultAsync(s => s.UserId == userId);

            if (student == null)
                return NotFound(new { message = "Student not found." });

            // Return only groups the student actively belongs to
            // and that use an approved Non-Visiting tutor.
            var groups = await (
                from m in db.StudyGroupMembers
                join g in db.StudyGroups
                    on m.StudyGroupId equals g.StudyGroupId
                join c in db.Courses
                    on g.CourseId equals c.CourseId
                join t in db.Tutors
                    on g.TutorId equals t.TutorId
                where m.StudentId == student.StudentId
                      && m.Status == "Active"
                      && t.TeachingMode == "Non-Visiting"
                      && t.Status == "Approved"
                select new
                {
                    g.StudyGroupId,
                    g.GroupName,
                    g.TutorId,
                    g.CourseId,
                    courseTitle = c.CourseTitle,
                    tutorName = db.Users
                        .Where(u => u.UserId == t.UserId)
                        .Select(u => u.FullName)
                        .FirstOrDefault(),
                    g.CreatedByStudentId,
                    g.MaxStudents,
                    g.Status,
                    m.JoinedDate
                })
                .OrderByDescending(g => g.JoinedDate)
                .ToListAsync();

            var result = new List<object>();

            foreach (var group in groups)
            {
                int count = await db.StudyGroupMembers.CountAsync(m =>
                    m.StudyGroupId == group.StudyGroupId &&
                    m.Status == "Active");

                int maxStudents = Math.Min(group.MaxStudents, 10);

                result.Add(new
                {
                    group.StudyGroupId,
                    group.GroupName,
                    group.TutorId,
                    group.tutorName,
                    group.CourseId,
                    group.courseTitle,
                    group.CreatedByStudentId,
                    maxStudents,
                    totalMembers = count,
                    remainingSlots = Math.Max(0, maxStudents - count),
                    group.Status,
                    isCreator = group.CreatedByStudentId == student.StudentId,
                    group.JoinedDate
                });
            }

            return Ok(result);
        }

        private double CalculateDistance(double lat1, double lon1, double lat2, double lon2)
        {
            // Earth radius in kilometers
            const double R = 6371;

            // Convert degrees to radians
            double dLat = DegreesToRadians(lat2 - lat1);
            double dLon = DegreesToRadians(lon2 - lon1);

            double a = Math.Sin(dLat / 2) * Math.Sin(dLat / 2) +
                       Math.Cos(DegreesToRadians(lat1)) *
                       Math.Cos(DegreesToRadians(lat2)) *
                       Math.Sin(dLon / 2) * Math.Sin(dLon / 2);

            double c = 2 * Math.Atan2(Math.Sqrt(a), Math.Sqrt(1 - a));

            double distance = R * c;

            return distance;
        }
        private double DegreesToRadians(double degrees)
        {
            return degrees * (Math.PI / 180);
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

        private int GetGradeOrder(string? grade)
        {
            string value =
                (grade ?? "")
                .Trim()
                .ToUpper();

            return value switch
            {
                "A+" => 1,
                "A" => 2,
                "A-" => 3,

                "B+" => 4,
                "B" => 5,
                "B-" => 6,

                "C+" => 7,
                "C" => 8,
                "C-" => 9,

                "D+" => 10,
                "D" => 11,
                "D-" => 12,

                "E+" => 13,
                "E" => 14,
                "E-" => 15,

                "F" => 16,

                _ => 99
            };
        }

        private bool TryParseTimeRange(string timeRange, out TimeSpan startTime, out TimeSpan endTime)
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

        private bool IsTimeOverlapping(TimeSpan requestedStart, TimeSpan requestedEnd, TimeOnly bookedStart, TimeOnly bookedEnd)
        {
            TimeSpan bookedStartTime = bookedStart.ToTimeSpan();
            TimeSpan bookedEndTime = bookedEnd.ToTimeSpan();

            return
                requestedStart < bookedEndTime &&
                requestedEnd > bookedStartTime;
        }

        // =========================================================
        // SAVE COURSE CONTENT FILE
        // =========================================================
        private async Task<string> SaveCourseContent(IFormFile file, int studentId, int courseId)
        {
            if (file == null ||
                file.Length == 0)
            {
                return string.Empty;
            }

            // =====================================================
            // ALLOWED FILE TYPES
            // =====================================================

            var allowedExtensions =
                new HashSet<string>(
                    StringComparer.OrdinalIgnoreCase)
                {
                ".pdf",
                ".doc",
                ".docx",
                ".jpg",
                ".jpeg",
                ".png"
                };

            // =====================================================
            // EXTENSION
            // =====================================================

            string extension =
                Path.GetExtension(
                    file.FileName
                );

            if (string.IsNullOrWhiteSpace(extension) ||
                !allowedExtensions.Contains(extension))
            {
                return "Invalid";
            }

            // =====================================================
            // WWWROOT
            // =====================================================

            string webRootPath =
                _environment.WebRootPath;

            if (string.IsNullOrWhiteSpace(webRootPath))
            {
                webRootPath =
                    Path.Combine(
                        Directory.GetCurrentDirectory(),
                        "wwwroot"
                    );
            }

            // =====================================================
            // CREATE FOLDER
            // =====================================================

            string folder =
                Path.Combine(
                    webRootPath,
                    "CourseContent"
                );

            if (!Directory.Exists(folder))
            {
                Directory.CreateDirectory(folder);
            }

            // =====================================================
            // UNIQUE FILE NAME
            // =====================================================

            string uniqueFileName =
                $"Student_{studentId}" +
                $"_Course_{courseId}" +
                extension.ToLowerInvariant();

            // =====================================================
            // FULL FILE PATH
            // =====================================================

            string fullFilePath =
                Path.Combine(
                    folder,
                    uniqueFileName
                );

            // =====================================================
            // SAVE FILE
            // =====================================================

            await using (
                var stream =
                    new FileStream(
                        fullFilePath,
                        FileMode.Create,
                        FileAccess.Write,
                        FileShare.None)
            )
            {
                await file.CopyToAsync(stream);
            }

            // =====================================================
            // DATABASE PATH
            // =====================================================

            return
                "/CourseContent/" +
                uniqueFileName;
        }

    }

    //Dto stand for (Data Transfer Object)
    public class TutorAvailableSlotDto
    {
        public string day { get; set; }
        public string time { get; set; }
        // New
        public bool is_available { get; set; }
        public string availability_message { get; set; }
        public string request_type { get; set; }
        public DateOnly? class_date { get; set; }
        // =====================================================
        // LT ROOM INFORMATION
        // =====================================================

        public int? lt_room_id { get; set; }

        public string lt_room_name { get; set; }

        public int? lt_room_capacity { get; set; }

        public int? lt_booked_count { get; set; }

        public int? lt_remaining_capacity { get; set; }

    }

    public class TutorSearchResultDto
    {
        public int tutor_id { get; set; }

        public string? tutor_name { get; set; }

        public string? location { get; set; }

        public double distance { get; set; }

        public double tutor_radius { get; set; }

        // ==========================================
        // COURSE INFORMATION
        // ==========================================

        public string? institute { get; set; }

        public string? grade { get; set; }

        public decimal hourly_rate { get; set; }

        // ==========================================
        // FEEDBACK
        // ==========================================

        public double average_rating { get; set; }

        public int total_reviews { get; set; }

        // ==========================================
        // SLOTS
        // ==========================================

        public List<TutorAvailableSlotDto> common_slots { get; set; }
            = new List<TutorAvailableSlotDto>();
    }
    //to get all classes of student
    public class StudentClassDto
    {
        public int request_id { get; set; }
        public string tutor_name { get; set; }
        public string course_name { get; set; }
        public DateTime? request_date { get; set; }
        public string time { get; set; }
    }


    public class CreateRequestDto
    {
        public int course_id { get; set; }

        // Each tutor has an individual day and time
        public List<CreateTutorRequestDto> tutor_requests { get; set; } = new();

        public string learning_mode { get; set; }

        public int? learning_duration { get; set; }

        public string? learning_duration_unit { get; set; }

        public string? plan_type { get; set; }

        public int? requested_duration_weeks { get; set; }

        public int? requested_classes_per_week { get; set; }

        public DateOnly? start_date { get; set; }
    }

    public class CreateTutorRequestDto
    {
        public int tutor_id { get; set; }

        public string day { get; set; }

        public string time { get; set; }

        // ALL weekly slots the student selected for this
        // tutor (exactly 1, 2 or 4 according to the
        // enrolled course plan). When omitted, the single
        // day/time pair above is used as the only slot.
        public List<CreateRequestSlotDto>? slots { get; set; }
    }

    // One weekly slot (day + time range) selected by
    // the student, e.g. day: "Monday",
    // time: "4:00-5:00 pm"
    public class CreateRequestSlotDto
    {
        public string day { get; set; }

        public string time { get; set; }
    }

    public class StudentSaveScheduleDto
    {
        public string? availabilityType { get; set; }

        public DateOnly? startDate { get; set; }

        public DateOnly? endDate { get; set; }

        public List<StudentSlotDto>? slots { get; set; }
    }

    public class StudentSlotDto
    {
        public string? day { get; set; }

        public string? time { get; set; }
    }

    public class AddStudentCoursesDto
    {
        public List<int>? courseIds { get; set; }
        public string? planKey { get; set; }
    }

    //Get tutor with Course
    public class StudentTutorCourseDto
    {
        public int TutorId { get; set; }

        public string TutorName { get; set; }

        public int CourseId { get; set; }

        public string CourseName { get; set; }

        public bool IsCompleted { get; set; }

        public DateTime? CompletedDate { get; set; }

        public bool FeedbackGiven { get; set; }

        public string Grade { get; set; }
    }
    public class StudentGradeRequest
    {
        public int CourseId { get; set; }

        public string Grade { get; set; } = "";
    }

    //Give Feedback
    public class StudentFeedbackRequest
    {
        public int TutorId { get; set; }
        public int CourseId { get; set; }
        public int Rating { get; set; }
        public string Comment { get; set; }
    }
    // Single slot
    public class studentCommonSlotDto
    {
        public string Day { get; set; }
        public string Time { get; set; }
    }

    // Result wrapper
    public class StudentCommonSlotDto
    {
        public bool Found { get; set; }
        public List<studentCommonSlotDto> Slots { get; set; } = new();
    }

    //To Upload Course Content
    public class UploadCourseContentDto
    {
        public int course_id { get; set; }

        public string? description { get; set; }

        public List<IFormFile>? files { get; set; }
    }

    public class UpdateCourseContentDto
    {
        public string? title { get; set; }

        public string? description { get; set; }

        public IFormFile? file { get; set; }
    }

    //Non-Visiting Tutor Search
    public class NonVisitingTutorSearchResultDto
    {
        public int tutor_id { get; set; }

        public string? tutor_name { get; set; }

        public string? location { get; set; }

        public string? qualification { get; set; }

        public int? experience { get; set; }

        public string? teaching_mode { get; set; }

        public int course_id { get; set; }

        public string? institute { get; set; }

        public string? grade { get; set; }

        public decimal hourly_rate { get; set; }

        public double average_rating { get; set; }

        public int total_reviews { get; set; }

        public List<TutorAvailableSlotDto> common_slots { get; set; }
            = new List<TutorAvailableSlotDto>();
    }

    public class AddFriendRequest
    {
        public int FriendStudentId { get; set; }
    }

    public class FriendRequestActionRequest
    {
        public int FriendshipId { get; set; }
    }

    public class CreateStudyGroupDTO
    {
        [Required]
        [StringLength(100)]
        public string GroupName { get; set; } = string.Empty;

        [Required]
        public int TutorId { get; set; }

        [Required]
        public int CourseId { get; set; }
    }

    public class AddStudyGroupMemberDTO
    {
        [Required]
        public int StudyGroupId { get; set; }

        [Required]
        public int StudentId { get; set; }
    }

    public class RespondGroupInvitationDTO
    {
        public int InvitationId { get; set; }

        // Accept or Reject
        public string Response { get; set; }
    }
    public class EditStudentProfileDTO
    {
        public string FullName { get; set; }

        public string Phone { get; set; }

        public string Cnic { get; set; }

        public string Location { get; set; }

        public double? Latitude { get; set; }

        public double? Longitude { get; set; }
    }
}
















































//using HouseofTutorAPI.Models;
//using HouseofTutorAPI.Services;
//using Microsoft.AspNetCore.Authorization;
//using Microsoft.AspNetCore.Http;
//using Microsoft.AspNetCore.Mvc;
//using Microsoft.EntityFrameworkCore;
//using System.ComponentModel.DataAnnotations;
//using System.IdentityModel.Tokens.Jwt;
//using System.Net.Http.Json;
//using System.Linq;
//using System.Security.Claims;
//using static System.Runtime.InteropServices.JavaScript.JSType;


//namespace HouseofTutorAPI.Controllers
//{
//    [Route("api/[controller]")]
//    [ApiController]
//    [Authorize]
//    public class StudentController : ControllerBase
//    {
//        private readonly HouseofTutorContext db;
//        private readonly IWebHostEnvironment _environment;
//        private readonly CourseLeaveService _courseLeaveService;
//        private readonly NotificationService _notificationService;
//        private readonly ITravelTimeService _travelTimeService;

//        public StudentController(
//            HouseofTutorContext _db,
//            IWebHostEnvironment environment,
//            CourseLeaveService courseLeaveService,
//            NotificationService notificationService,
//            ITravelTimeService travelTimeService)
//        {
//            db = _db;
//            _environment = environment;
//            _courseLeaveService = courseLeaveService;
//            _notificationService = notificationService;
//            _travelTimeService = travelTimeService;
//        }

//        //Save Schedule like Tutor(Multiple)
//        [Authorize]
//        [HttpPost("save-student-schedule")]
//        public async Task<IActionResult> SaveStudentSchedule([FromBody] StudentSaveScheduleDto dto)
//        {
//            // ====================================================
//            // VALIDATE DTO
//            // ====================================================
//            if (dto == null)
//            {
//                return BadRequest(new
//                {
//                    message = "No data provided"
//                });
//            }

//            // ====================================================
//            // GET USER
//            // ====================================================
//            var userIdClaim =
//                User.FindFirst(ClaimTypes.NameIdentifier);

//            if (userIdClaim == null)
//            {
//                return Unauthorized(new
//                {
//                    message = "Invalid token"
//                });
//            }

//            int userId = int.Parse(userIdClaim.Value);

//            var student = await db.Students
//                .FirstOrDefaultAsync(s =>
//                    s.UserId == userId);

//            if (student == null)
//            {
//                return NotFound(new
//                {
//                    message = "Student not found"
//                });
//            }

//            // ====================================================
//            // REMOVE OLD SCHEDULES
//            // ====================================================
//            var oldSchedules = await db.StudentSchedules
//                .Where(s => s.StudentId == student.StudentId)
//                .ToListAsync();

//            if (oldSchedules.Any())
//            {
//                db.StudentSchedules.RemoveRange(oldSchedules);
//                await db.SaveChangesAsync();
//            }

//            // ====================================================
//            // VALIDATION
//            // ====================================================
//            if (dto.slots == null || dto.slots.Count == 0)
//            {
//                return BadRequest(new
//                {
//                    message = "Please select schedule slots"
//                });
//            }

//            var newSchedules = new List<StudentSchedule>();

//            // ====================================================
//            // SPECIFIC TIME
//            // ====================================================
//            if (dto.availabilityType?.ToLower() == "specific")
//            {
//                if (dto.startDate == null ||
//                    dto.endDate == null)
//                {
//                    return BadRequest(new
//                    {
//                        message =
//                            "Start date and End date required"
//                    });
//                }

//                foreach (var slot in dto.slots)
//                {
//                    newSchedules.Add(new StudentSchedule
//                    {
//                        StudentId = student.StudentId,

//                        Day = slot.day.Trim(),
//                        Time = slot.time.Trim(),

//                        StartDate = dto.startDate,
//                        EndDate = dto.endDate,

//                        Type = "Specific Time"
//                    });
//                }
//            }

//            // ====================================================
//            // FULL TIME
//            // ====================================================
//            else
//            {
//                foreach (var slot in dto.slots)
//                {
//                    newSchedules.Add(new StudentSchedule
//                    {
//                        StudentId = student.StudentId,

//                        Day = slot.day.Trim(),
//                        Time = slot.time.Trim(),

//                        StartDate = null,
//                        EndDate = null,

//                        Type = "Full Time"
//                    });
//                }
//            }

//            // ====================================================
//            // SAVE NEW SCHEDULE
//            // ====================================================
//            await db.StudentSchedules
//                .AddRangeAsync(newSchedules);

//            await db.SaveChangesAsync();

//            return Ok(new
//            {
//                message =
//                    "Student schedule updated successfully",

//                total = newSchedules.Count
//            });
//        }

//        [Authorize]
//        [HttpGet("get-student-schedules")]
//        public async Task<IActionResult> GetStudentSchedules()
//        {
//            try
//            {
//                var userIdClaim = User.FindFirst(ClaimTypes.NameIdentifier);

//                if (userIdClaim == null)
//                {
//                    return Unauthorized(new { message = "Invalid token" });
//                }

//                int userId = int.Parse(userIdClaim.Value);

//                var student = await db.Students
//                    .AsNoTracking()
//                    .FirstOrDefaultAsync(s => s.UserId == userId);

//                if (student == null)
//                {
//                    return NotFound(new { message = "Student not found" });
//                }

//                var schedules = await db.StudentSchedules
//                    .AsNoTracking()
//                    .Where(s => s.StudentId == student.StudentId)
//                    .ToListAsync();

//                var requests = await db.Requests
//                    .AsNoTracking()
//                    .Where(r =>
//                        r.StudentId == student.StudentId &&
//                        r.Status == "Accepted")
//                    .ToListAsync();

//                // Normalize day names: Monday = Mon, Tuesday = Tue, etc.
//                static string NormalizeDay(string day)
//                {
//                    if (string.IsNullOrWhiteSpace(day))
//                        return "";

//                    string value = day.Trim().ToLower();

//                    if (value.StartsWith("mon")) return "mon";
//                    if (value.StartsWith("tue")) return "tue";
//                    if (value.StartsWith("wed")) return "wed";
//                    if (value.StartsWith("thu")) return "thu";
//                    if (value.StartsWith("fri")) return "fri";
//                    if (value.StartsWith("sat")) return "sat";
//                    if (value.StartsWith("sun")) return "sun";

//                    return value;
//                }

//                static string NormalizeTime(string raw)
//                {
//                    if (string.IsNullOrWhiteSpace(raw))
//                        return "";

//                    string value = raw.Trim();

//                    // Remove a day prefix if present, e.g. Fri, 10:00-11:00 am
//                    int commaIndex = value.IndexOf(", ");

//                    if (commaIndex >= 0)
//                        value = value.Substring(commaIndex + 2).Trim();

//                    return System.Text.RegularExpressions.Regex
//                        .Replace(value.ToLower(), @"\s+", "")
//                        .Replace("–", "-")
//                        .Replace("—", "-");
//                }

//                var result = schedules.Select(schedule =>
//                {
//                    string scheduleDay = NormalizeDay(schedule.Day);
//                    string scheduleTime = NormalizeTime(schedule.Time);

//                    var classRequest = requests.FirstOrDefault(r =>
//                        NormalizeDay(r.Day) == scheduleDay &&
//                        NormalizeTime(r.Time) == scheduleTime
//                    );

//                    string slotStatus = "green";

//                    if (classRequest != null)
//                    {
//                        string requestType =
//                            (classRequest.RequestType ?? "").Trim();

//                        if (
//                            requestType.Equals(
//                                "Reschedule",
//                                StringComparison.OrdinalIgnoreCase
//                            ) ||
//                            requestType.Equals(
//                                "Preschedule",
//                                StringComparison.OrdinalIgnoreCase
//                            )
//                        )
//                        {
//                            slotStatus = "yellow";
//                        }
//                        else
//                        {
//                            slotStatus = "red";
//                        }
//                    }

//                    return new
//                    {
//                        id = schedule.ScheduleId,
//                        day = schedule.Day,
//                        time = schedule.Time,
//                        startDate = schedule.StartDate,
//                        endDate = schedule.EndDate,
//                        type = schedule.Type,

//                        slot_status = slotStatus,
//                        request_type = classRequest?.RequestType,
//                        request_id = classRequest?.RequestId
//                    };
//                }).ToList();

//                return Ok(result);
//            }
//            catch (Exception ex)
//            {
//                return StatusCode(500, new
//                {
//                    message = ex.Message
//                });
//            }
//        }

//        //Get The Schedule from Database to show in DropDown
//        [Authorize]
//        [HttpGet("get-student-schedule")]
//        public async Task<IActionResult> GetStudentSchedule()
//        {
//            try
//            {
//                var userIdClaim = User.FindFirst(ClaimTypes.NameIdentifier);

//                if (userIdClaim == null)
//                    return Unauthorized(new { message = "Invalid token" });

//                int userId = int.Parse(userIdClaim.Value);

//                var student = await db.Students
//                    .FirstOrDefaultAsync(s => s.UserId == userId);

//                if (student == null)
//                    return NotFound(new { message = "Student not found" });

//                var schedules = await db.StudentSchedules
//                    .Where(s => s.StudentId == student.StudentId)
//                    .Select(s => new
//                    {
//                        day = s.Day,
//                        time = s.Time
//                    })
//                    .OrderBy(s => s.day)
//                    .ThenBy(s => s.time)
//                    .ToListAsync();

//                return Ok(new
//                {
//                    success = true,
//                    message = "Student schedule fetched successfully",
//                    data = schedules
//                });
//            }
//            catch (Exception ex)
//            {
//                return StatusCode(500, new
//                {
//                    success = false,
//                    message = "Error fetching schedule",
//                    error = ex.Message
//                });
//            }
//        }

//        [Authorize]
//        [HttpGet("my-courses-for-student-add-courses")] // get courses of student  for frontend (StudentAddCourses)
//        public async Task<IActionResult> GetStudentCoursesForStudentAddCourses()
//        {
//            var userIdClaim = User.FindFirst(ClaimTypes.NameIdentifier)
//                              ?? User.FindFirst("sub");

//            if (userIdClaim == null)
//                return Unauthorized(new { message = "Invalid token" });

//            int userId = int.Parse(userIdClaim.Value);

//            var student = await db.Students
//                .FirstOrDefaultAsync(s => s.UserId == userId);

//            if (student == null)
//                return NotFound(new { message = "Student not found" });

//            var courses = await db.StudentCourses
//                .Where(sc => sc.StudentId == student.StudentId)
//                .Select(sc => new
//                {
//                    course_id = sc.Course.CourseId,
//                    course_name = sc.Course.CourseTitle,
//                    selected_plan_type = sc.SelectedPlanType,
//                    selected_duration_weeks = sc.SelectedDurationWeeks,
//                    selected_classes_per_week = sc.SelectedClassesPerWeek,
//                    selected_total_classes = sc.SelectedTotalClasses
//                })
//                .ToListAsync();

//            return Ok(courses);
//        }

//        [Authorize]
//        [HttpGet("my-courses")] // get courses of student which Class is not Accepted and for frontend (StudentCourses)
//        public async Task<IActionResult> GetStudentCourses()
//        {
//            var userIdClaim = User.FindFirst(ClaimTypes.NameIdentifier)
//                              ?? User.FindFirst("sub");

//            if (userIdClaim == null)
//                return Unauthorized(new { message = "Invalid token" });

//            int userId = int.Parse(userIdClaim.Value);

//            var student = await db.Students
//                .FirstOrDefaultAsync(s => s.UserId == userId);

//            if (student == null)
//                return NotFound(new { message = "Student not found" });

//            var courses = await db.StudentCourses
//                .Where(sc => sc.StudentId == student.StudentId)

//                // Hide courses whose request has already been Accepted
//                .Where(sc => !db.Requests.Any(r =>
//                    r.StudentId == student.StudentId &&
//                    r.CourseId == sc.CourseId &&
//                    r.Status == "Accepted"))

//                .Include(sc => sc.Course)
//                .Select(sc => new
//                {
//                    course_id = sc.Course.CourseId,
//                    course_name = sc.Course.CourseTitle,
//                    selected_plan_type = sc.SelectedPlanType,
//                    selected_duration_weeks = sc.SelectedDurationWeeks,
//                    selected_classes_per_week = sc.SelectedClassesPerWeek,
//                    selected_total_classes = sc.SelectedTotalClasses
//                })
//                .ToListAsync();

//            return Ok(courses);
//        }

//        [Authorize]// GET ALL COURSES WITH SEARCH BY COURSE NAME OR COURSE CODE
//        [HttpGet("all-courses")]
//        public async Task<IActionResult> GetAllCourses([FromQuery] string? search = null)
//        {
//            try
//            {
//                var userIdClaim = User.FindFirst(ClaimTypes.NameIdentifier)
//                                  ?? User.FindFirst("sub");

//                if (userIdClaim == null)
//                    return Unauthorized(new
//                    {
//                        success = false,
//                        message = "Invalid token"
//                    });

//                int userId = int.Parse(userIdClaim.Value);

//                var student = await db.Students
//                    .FirstOrDefaultAsync(s => s.UserId == userId);

//                if (student == null)
//                    return NotFound(new
//                    {
//                        success = false,
//                        message = "Student not found"
//                    });

//                // Get courses already selected by student
//                var selectedCourseIds = await db.StudentCourses
//                    .Where(sc => sc.StudentId == student.StudentId)
//                    .Select(sc => sc.CourseId)
//                    .ToListAsync();

//                // Get courses excluding already selected courses
//                var query = db.Courses
//                    .Where(c => !selectedCourseIds.Contains(c.CourseId));

//                // Search by Course Name OR Course Code
//                if (!string.IsNullOrWhiteSpace(search))
//                {
//                    search = search.Trim();

//                    query = query.Where(c =>
//                        (c.CourseTitle != null &&
//                         c.CourseTitle.Contains(search))
//                        ||
//                        c.CourseCodes.Any(cc =>
//                            cc.CourseCode1.Contains(search))
//                    );
//                }

//                // Return course details with all associated codes
//                var courses = await query
//                    .OrderBy(c => c.CourseTitle)
//                    .Select(c => new
//                    {
//                        course_id = c.CourseId,

//                        course_name = c.CourseTitle,

//                        course_codes = c.CourseCodes
//                            .Select(cc => new
//                            {
//                                course_code_id = cc.CourseCodeId,
//                                course_code = cc.CourseCode1,
//                                institute = cc.Institute,
//                                program = cc.Program,
//                                description = cc.Description
//                            })
//                            .ToList()
//                    })
//                    .ToListAsync();

//                return Ok(new
//                {
//                    success = true,
//                    message = "Courses fetched successfully",
//                    total = courses.Count,
//                    data = courses
//                });
//            }
//            catch (Exception ex)
//            {
//                return StatusCode(500, new
//                {
//                    success = false,
//                    message = "Error fetching courses",
//                    error = ex.Message
//                });
//            }
//        }


//        // Enroll a student in a course with one of the supported 16-class plans.
//        [Authorize]
//        [HttpPost("add-courses")]
//        public async Task<IActionResult> AddStudentCourses([FromBody] AddStudentCoursesDto dto)
//        {
//            if (dto?.courseIds == null || dto.courseIds.Count == 0 || dto.courseIds.Any(id => id <= 0))
//                return BadRequest(new { message = "Select at least one valid course." });

//            var planKey = dto.planKey?.Trim().ToLowerInvariant();
//            var plan = planKey switch
//            {
//                "normal" => (Type: "Normal", Weeks: 16, ClassesPerWeek: 1),
//                "fast8" => (Type: "Accelerated", Weeks: 8, ClassesPerWeek: 2),
//                "fast4" => (Type: "Accelerated", Weeks: 4, ClassesPerWeek: 4),
//                _ => (Type: "", Weeks: 0, ClassesPerWeek: 0)
//            };
//            if (plan.Weeks == 0)
//                return BadRequest(new { message = "Choose Normal (16/1), Fast Track (8/2), or Fast Track (4/4)." });

//            var userIdClaim = User.FindFirst(ClaimTypes.NameIdentifier) ?? User.FindFirst("sub");
//            if (!int.TryParse(userIdClaim?.Value, out var userId))
//                return Unauthorized(new { message = "Invalid token." });
//            var student = await db.Students.FirstOrDefaultAsync(x => x.UserId == userId);
//            if (student == null)
//                return NotFound(new { message = "Student not found." });

//            var ids = dto.courseIds.Distinct().ToList();
//            var existingCourseIds = await db.Courses.Where(c => ids.Contains(c.CourseId))
//                .Select(c => c.CourseId).ToListAsync();
//            if (existingCourseIds.Count != ids.Count)
//                return BadRequest(new { message = "One or more courses do not exist." });
//            var alreadyEnrolled = await db.StudentCourses.AnyAsync(sc =>
//                sc.StudentId == student.StudentId && ids.Contains(sc.CourseId));
//            if (alreadyEnrolled)
//                return Conflict(new { message = "You are already enrolled in one or more selected courses." });

//            db.StudentCourses.AddRange(ids.Select(id => new StudentCourse
//            {
//                StudentId = student.StudentId,
//                CourseId = id,
//                SelectedPlanType = plan.Type,
//                SelectedDurationWeeks = plan.Weeks,
//                SelectedClassesPerWeek = plan.ClassesPerWeek,
//                SelectedTotalClasses = 16
//            }));
//            try
//            {
//                await db.SaveChangesAsync();
//            }
//            catch (DbUpdateException)
//            {
//                // A concurrent enrollment can violate the existing composite key.
//                if (await db.StudentCourses.AsNoTracking().AnyAsync(sc =>
//                    sc.StudentId == student.StudentId && ids.Contains(sc.CourseId)))
//                    return Conflict(new { message = "You are already enrolled in one or more selected courses." });
//                throw;
//            }
//            return Ok(new
//            {
//                message = "Course enrolled successfully.",
//                added = ids.Count,
//                plan_type = plan.Type,
//                duration_weeks = plan.Weeks,
//                classes_per_week = plan.ClassesPerWeek,
//                total_classes = 16
//            });
//        }


//        // =====================================================
//        // TOP 5 TUTOR RECOMMENDATIONS
//        // =====================================================
//        // This is a read-only recommendation endpoint. It deliberately does
//        // not change Student_Course or create a second enrollment mechanism.
//        // Tutor selection continues through the existing create-request flow.
//        [Authorize]
//        [HttpGet("top-tutors")]
//        public async Task<IActionResult> GetTopTutors([FromQuery] int courseId)
//        {
//            try
//            {
//                if (courseId <= 0)
//                {
//                    return BadRequest(new { message = "A valid course is required." });
//                }

//                var userIdClaim = User.FindFirst(ClaimTypes.NameIdentifier)
//                                  ?? User.FindFirst("sub");

//                if (!int.TryParse(userIdClaim?.Value, out int userId))
//                {
//                    return Unauthorized(new { message = "Invalid token." });
//                }

//                var student = await db.Students
//                    .AsNoTracking()
//                    .FirstOrDefaultAsync(s => s.UserId == userId);

//                if (student == null)
//                {
//                    return NotFound(new { message = "Student not found." });
//                }

//                var course = await db.Courses
//                    .AsNoTracking()
//                    .Where(c => c.CourseId == courseId)
//                    .Select(c => new { c.CourseId, c.CourseTitle })
//                    .FirstOrDefaultAsync();

//                if (course == null)
//                {
//                    return NotFound(new { message = "Course not found." });
//                }

//                var enrollment = await db.StudentCourses
//                    .AsNoTracking()
//                    .FirstOrDefaultAsync(sc =>
//                        sc.StudentId == student.StudentId &&
//                        sc.CourseId == courseId);

//                // A Tutor_Course row is the existing record that says a tutor
//                // teaches the selected course. Approved is the current admin
//                // status; Active is retained for existing/seeded records.
//                // Rejected course verification is not eligible. Pending stays
//                // visible for compatibility with the existing tutor search.
//                var eligibleTutors = await
//                (
//                    from tc in db.TutorCourses.AsNoTracking()
//                    join t in db.Tutors.AsNoTracking()
//                        on tc.TutorId equals t.TutorId
//                    join u in db.Users.AsNoTracking()
//                        on t.UserId equals u.UserId
//                    where
//                        tc.CourseId == courseId &&
//                        (t.Status == "Approved" || t.Status == "Active") &&
//                        (t.TeachingMode == "Visiting" ||
//                         t.TeachingMode == "Non-Visiting") &&
//                        u.AccountStatus == "Active" &&
//                        tc.GradeVerificationStatus != "Rejected"
//                    select new
//                    {
//                        TutorId = t.TutorId,
//                        TutorName = u.FullName,
//                        Qualification = t.Qualification,
//                        Experience = t.Experience,
//                        TeachingMode = t.TeachingMode,
//                        Location = t.Location,
//                        Institute = tc.Institute,
//                        Grade = tc.Grade,
//                        LabCompleted = tc.LabCompleted,
//                        VerificationStatus = tc.GradeVerificationStatus
//                    }
//                ).ToListAsync();

//                var eligibleTutorIds = eligibleTutors
//                    .Select(x => x.TutorId)
//                    .ToList();

//                // Use actual student feedback for this course only. This matches
//                // the rating scope used by the existing tutor search endpoints.
//                // Null ratings and feedback not marked as Student are excluded.
//                var ratings = await db.Feedbacks
//                    .AsNoTracking()
//                    .Where(f =>
//                        f.CourseId == courseId &&
//                        f.FeedbackBy == "Student" &&
//                        f.StudentId != null &&
//                        f.TutorId != null &&
//                        f.Rating != null &&
//                        eligibleTutorIds.Contains(f.TutorId.GetValueOrDefault()))
//                    .GroupBy(f => f.TutorId.GetValueOrDefault())
//                    .Select(g => new
//                    {
//                        TutorId = g.Key,
//                        AverageRating = g.Average(x => x.Rating),
//                        TotalFeedback = g.Count()
//                    })
//                    .ToListAsync();

//                var ratingsLookup = ratings.ToDictionary(x => x.TutorId);

//                // Do not round before ordering: the unrounded database average
//                // determines rank. Ties use feedback count and then stable
//                // name/id ordering so the result is deterministic.
//                var rankedTutors = eligibleTutors
//                    .Select(x =>
//                    {
//                        ratingsLookup.TryGetValue(x.TutorId, out var rating);

//                        return new
//                        {
//                            x.TutorId,
//                            x.TutorName,
//                            x.Qualification,
//                            x.Experience,
//                            x.TeachingMode,
//                            x.Location,
//                            x.Institute,
//                            x.Grade,
//                            x.LabCompleted,
//                            x.VerificationStatus,
//                            AverageRating = rating == null
//                                ? 0d
//                                : rating.AverageRating ?? 0d,
//                            TotalFeedback = rating?.TotalFeedback ?? 0
//                        };
//                    })
//                    .OrderByDescending(x => x.AverageRating)
//                    .ThenByDescending(x => x.TotalFeedback)
//                    .ThenBy(x => x.TutorName ?? string.Empty)
//                    .ThenBy(x => x.TutorId)
//                    .Take(5)
//                    .ToList();

//                var topTutorIds = rankedTutors
//                    .Select(x => x.TutorId)
//                    .ToList();

//                // Load profile-only relations for just the five returned tutors,
//                // rather than adding a second profile controller or service.
//                var previousTeachers = await db.TutorPreviousTeachers
//                    .AsNoTracking()
//                    .Where(x =>
//                        topTutorIds.Contains(x.TutorId) &&
//                        (x.CourseId == courseId || x.CourseId == null))
//                    .Select(x => new
//                    {
//                        TutorId = x.TutorId,
//                        PreviousTeacherId = x.PreviousTeacherId,
//                        TeacherName = x.TeacherName,
//                        Institute = x.Institute,
//                        CourseId = x.CourseId,
//                        StudyYear = x.StudyYear,
//                        Description = x.Description
//                    })
//                    .ToListAsync();

//                var programmingLanguages = await
//                (
//                    from tpl in db.TutorCourseProgrammingLanguages.AsNoTracking()
//                    join pl in db.ProgrammingLanguages.AsNoTracking()
//                        on tpl.LanguageId equals pl.LanguageId
//                    where
//                        topTutorIds.Contains(tpl.TutorId) &&
//                        tpl.CourseId == courseId &&
//                        pl.Status == true
//                    select new
//                    {
//                        TutorId = tpl.TutorId,
//                        LanguageId = pl.LanguageId,
//                        LanguageName = pl.LanguageName
//                    }
//                ).ToListAsync();

//                return Ok(new
//                {
//                    success = true,
//                    course_id = course.CourseId,
//                    course_name = course.CourseTitle,
//                    is_enrolled = enrollment != null,
//                    rating_scope = "selected_course",
//                    total_eligible_tutors = eligibleTutors.Count,
//                    rated_eligible_tutors = ratings.Count,
//                    total_returned = rankedTutors.Count,
//                    tutors = rankedTutors.Select((x, index) => new
//                    {
//                        rank = index + 1,
//                        tutor_id = x.TutorId,
//                        tutor_name = x.TutorName,

//                        // The current Users table has no profile-picture
//                        // column. The React Native screen uses its bundled
//                        // avatar fallback when this value is null; no schema
//                        // or duplicate profile table is introduced here.
//                        profile_picture_url = (string?)null,
//                        average_rating = Math.Round(x.AverageRating, 2),
//                        total_feedback = x.TotalFeedback,
//                        // Keep the existing tutor-search field name as an
//                        // alias so other screens can consume this response.
//                        total_reviews = x.TotalFeedback,
//                        institute = x.Institute,
//                        qualification = x.Qualification,
//                        experience = x.Experience,
//                        teaching_mode = x.TeachingMode,
//                        location = x.Location,
//                        grade = x.Grade,
//                        lab_completed = x.LabCompleted,
//                        course_verification_status = x.VerificationStatus,
//                        previous_teachers = previousTeachers
//                            .Where(p => p.TutorId == x.TutorId)
//                            .Select(p => new
//                            {
//                                previous_teacher_id = p.PreviousTeacherId,
//                                teacher_name = p.TeacherName,
//                                institute = p.Institute,
//                                course_id = p.CourseId,
//                                study_year = p.StudyYear,
//                                description = p.Description
//                            })
//                            .ToList(),
//                        programming_languages = programmingLanguages
//                            .Where(p => p.TutorId == x.TutorId)
//                            .Select(p => new
//                            {
//                                language_id = p.LanguageId,
//                                language_name = p.LanguageName
//                            })
//                            .ToList()
//                    }).ToList()
//                });
//            }
//            catch (Exception ex)
//            {
//                Console.WriteLine("TOP TUTORS ERROR: " + ex.ToString());

//                return StatusCode(500, new
//                {
//                    success = false,
//                    message = "Unable to load top tutor recommendations.",
//                    error = ex.Message
//                });
//            }
//        }

//        [Authorize]
//        [HttpGet("search-by-time-location-visiting-tutor")]
//        public async Task<IActionResult> SearchTutorByTimeAndLocation(double? userLat = null, double? userLng = null, int courseId = 0, string sortBy = "feedback")
//        {
//            try
//            {
//                // =====================================================
//                // STEP 0: VERIFY STUDENT
//                // =====================================================

//                var userIdClaim = User.FindFirst(
//                    System.Security.Claims.ClaimTypes.NameIdentifier);

//                if (userIdClaim == null ||
//                    !int.TryParse(userIdClaim.Value, out int userId))
//                {
//                    return Unauthorized(new { message = "Invalid token or user ID." });
//                }

//                var student = await db.Students
//                    .FirstOrDefaultAsync(s => s.UserId == userId);

//                if (student == null)
//                {
//                    return Unauthorized(new { message = "Student account not found." });
//                }

//                int studentId = student.StudentId;

//                // =====================================================
//                // STEP 1: VALIDATE COURSE
//                // =====================================================

//                var courseExists = await db.Courses
//                    .AnyAsync(c => c.CourseId == courseId);

//                if (!courseExists)
//                {
//                    return NotFound(new { message = "Course not found." });
//                }

//                // =====================================================
//                // STEP 1.5: LOAD STUDENT'S ENROLLED COURSE PLAN
//                //
//                // The plan saved at enrollment decides how many common
//                // weekly slots a tutor must share with the student
//                // before the tutor is shown in the results:
//                //
//                //   1   -> Normal       16 weeks x 1 class/week -> 1 slot
//                //   2   -> Accelerated   8 weeks x 2 classes/week -> 2 slots
//                //   4   -> Accelerated   4 weeks x 4 classes/week -> 4 slots
//                // =====================================================

//                var enrollment = await db.StudentCourses
//                    .AsNoTracking()
//                    .FirstOrDefaultAsync(sc =>
//                        sc.StudentId == studentId &&
//                        sc.CourseId == courseId);

//                int requiredSlotsPerWeek =
//                    enrollment?.SelectedClassesPerWeek ?? 1;

//                if (requiredSlotsPerWeek < 1)
//                {
//                    requiredSlotsPerWeek = 1;
//                }

//                string enrolledPlanType =
//                    enrollment?.SelectedPlanType ?? "Normal";

//                // =====================================================
//                // STEP 2: NORMALIZE SORT
//                // =====================================================

//                sortBy = (sortBy ?? "feedback").Trim().ToLower();

//                var validSortOptions = new[]
//                {
//                    "institute", "feedback", "grade", "fee"
//                };

//                if (!validSortOptions.Contains(sortBy))
//                {
//                    sortBy = "feedback";
//                }

//                // =====================================================
//                // STEP 3: VALIDATE LOCATION
//                // =====================================================

//                if (userLat.HasValue != userLng.HasValue)
//                {
//                    return BadRequest(new { message = "Invalid student location." });
//                }

//                double? effectiveLat = userLat ?? student.Latitude;
//                double? effectiveLng = userLng ?? student.Longitude;

//                if (!effectiveLat.HasValue || !effectiveLng.HasValue)
//                {
//                    return BadRequest(new
//                    {
//                        message = "Student location is not available. Please update your location."
//                    });
//                }

//                if (!TravelTimeService.IsValidCoordinate(effectiveLat, effectiveLng))
//                {
//                    return BadRequest(new { message = "Invalid student location." });
//                }

//                double resolvedStudentLat = effectiveLat.Value;
//                double resolvedStudentLng = effectiveLng.Value;

//                // =====================================================
//                // STEP 4: LOAD STUDENT SCHEDULES
//                // =====================================================

//                var studentSchedules = await db.StudentSchedules
//                    .Where(x => x.StudentId == studentId)
//                    .ToListAsync();

//                if (studentSchedules.Count == 0)
//                {
//                    return NotFound(new
//                    {
//                        message = "Student has no schedules defined."
//                    });
//                }

//                // =====================================================
//                // STEP 5: LOAD ACCEPTED REQUESTS
//                // =====================================================

//                var acceptedRequests = await db.Requests
//                    .Where(r => r.Status == "Accepted")
//                    .Select(r => new
//                    {
//                        r.TutorId,
//                        r.Day,
//                        r.Time,
//                        r.RequestType,
//                        r.ClassDate
//                    })
//                    .ToListAsync();

//                // =====================================================
//                // STEP 6: LOAD VISITING TUTOR SCHEDULES
//                // =====================================================

//                var allTutorSchedules =
//                    await
//                    (
//                        from sch in db.Schedules

//                        join t in db.Tutors
//                            on sch.TutorId equals t.TutorId

//                        join u in db.Users
//                            on t.UserId equals u.UserId

//                        join tc in db.TutorCourses
//                            on new
//                            {
//                                TutorId = t.TutorId,
//                                CourseId = courseId
//                            }
//                            equals new
//                            {
//                                TutorId = tc.TutorId,
//                                CourseId = tc.CourseId
//                            }

//                        join tcr in db.TutorCourseRates
//                            on new
//                            {
//                                TutorId = t.TutorId,
//                                CourseId = courseId
//                            }
//                            equals new
//                            {
//                                TutorId = tcr.TutorId,
//                                CourseId = tcr.CourseId
//                            }

//                        where
//                            tc.CourseId == courseId &&
//                            t.TeachingMode == "Visiting" &&
//                            (t.Status == "Approved" || t.Status == "Active") &&
//                            u.AccountStatus == "Active"

//                        select new
//                        {
//                            TutorId = t.TutorId,
//                            Tutor = t,
//                            User = u,

//                            Institute = tc.Institute,
//                            Grade = tc.Grade,

//                            // NEW: LAB INFORMATION
//                            LabCompleted = tc.LabCompleted,

//                            HourlyRate = tcr.HourlyRate,

//                            SlotDay = sch.Day,
//                            SlotTime = sch.Time
//                        }
//                    )
//                    .ToListAsync();

//                Console.WriteLine(
//                    $"TOTAL VISITING TUTOR SLOTS: {allTutorSchedules.Count}");

//                // =====================================================
//                // STEP 6.1: LOAD PREVIOUS TEACHERS
//                // =====================================================
//                // Course-specific previous teachers + general teachers.
//                // General teachers have CourseId = NULL.
//                // =====================================================

//                var previousTeachers = await db.TutorPreviousTeachers
//                    .Where(x =>
//                        x.CourseId == courseId ||
//                        x.CourseId == null)
//                    .Select(x => new
//                    {
//                        x.TutorId,
//                        previous_teacher_id = x.PreviousTeacherId,
//                        teacher_name = x.TeacherName,
//                        institute = x.Institute,
//                        course_id = x.CourseId,
//                        study_year = x.StudyYear,
//                        description = x.Description
//                    })
//                    .ToListAsync();

//                var previousTeachersLookup = previousTeachers
//                    .GroupBy(x => x.TutorId)
//                    .ToDictionary(
//                        g => g.Key,
//                        g => g.Select(x => new
//                        {
//                            x.previous_teacher_id,
//                            x.teacher_name,
//                            x.institute,
//                            x.course_id,
//                            x.study_year,
//                            x.description
//                        }).ToList());

//                // =====================================================
//                // STEP 6.2: LOAD PROGRAMMING LANGUAGES
//                // =====================================================
//                // Get languages only for the selected course.
//                // =====================================================

//                var programmingLanguages =
//                    await
//                    (
//                        from tpl in db.TutorCourseProgrammingLanguages

//                        join pl in db.ProgrammingLanguages
//                            on tpl.LanguageId equals pl.LanguageId

//                        where
//                            tpl.CourseId == courseId &&
//                            pl.Status == true

//                        select new
//                        {
//                            tpl.TutorId,
//                            language_id = pl.LanguageId,
//                            language_name = pl.LanguageName
//                        }
//                    )
//                    .ToListAsync();

//                var programmingLanguagesLookup = programmingLanguages
//                    .GroupBy(x => x.TutorId)
//                    .ToDictionary(
//                        g => g.Key,
//                        g => g.Select(x => new
//                        {
//                            x.language_id,
//                            x.language_name
//                        }).ToList());

//                // =====================================================
//                // STEP 7: FIND COMMON SLOTS
//                // =====================================================

//                var tutorsWithCommonSlots = allTutorSchedules
//                    .GroupBy(x => x.TutorId)
//                    .Select(g =>
//                    {
//                        var tutorSlots = g.ToList();

//                        var commonSlots = new List<TutorAvailableSlotDto>();

//                        foreach (var ts in tutorSlots)
//                        {
//                            foreach (var ss in studentSchedules)
//                            {
//                                if (NormalizeDay(ts.SlotDay) !=
//                                    NormalizeDay(ss.Day))
//                                {
//                                    continue;
//                                }

//                                if (NormalizeTime(ts.SlotTime) !=
//                                    NormalizeTime(ss.Time))
//                                {
//                                    continue;
//                                }

//                                // -------------------------------------
//                                // PARSE TUTOR TIME
//                                // -------------------------------------

//                                if (!TryParseTimeRange(
//                                    ts.SlotTime,
//                                    out TimeSpan tutorStartTime,
//                                    out TimeSpan tutorEndTime))
//                                {
//                                    var exactRequest = acceptedRequests.FirstOrDefault(r =>
//                                        r.TutorId == ts.TutorId &&
//                                        NormalizeDay(r.Day) == NormalizeDay(ts.SlotDay) &&
//                                        NormalizeTime(r.Time) == NormalizeTime(ts.SlotTime));

//                                    if (exactRequest != null &&
//                                        string.Equals(
//                                            exactRequest.RequestType,
//                                            "Normal",
//                                            StringComparison.OrdinalIgnoreCase))
//                                    {
//                                        continue;
//                                    }

//                                    if (exactRequest != null)
//                                    {
//                                        commonSlots.Add(new TutorAvailableSlotDto
//                                        {
//                                            day = ts.SlotDay,
//                                            time = ts.SlotTime,
//                                            is_available = false,
//                                            availability_message =
//                                                $"Not Available on this {exactRequest.Day}. Available onward.",
//                                            request_type = exactRequest.RequestType,
//                                            class_date = exactRequest.ClassDate
//                                        });
//                                    }

//                                    continue;
//                                }

//                                // -------------------------------------
//                                // CHECK ACCEPTED REQUEST OVERLAP
//                                // -------------------------------------

//                                var request = acceptedRequests.FirstOrDefault(r =>
//                                    r.TutorId == ts.TutorId &&
//                                    NormalizeDay(r.Day) == NormalizeDay(ts.SlotDay) &&
//                                    (
//                                        (
//                                            TryParseTimeRange(
//                                                r.Time,
//                                                out TimeSpan requestStartTime,
//                                                out TimeSpan requestEndTime)
//                                            &&
//                                            IsTimeOverlapping(
//                                                tutorStartTime,
//                                                tutorEndTime,
//                                                TimeOnly.FromTimeSpan(requestStartTime),
//                                                TimeOnly.FromTimeSpan(requestEndTime))
//                                        )
//                                        ||
//                                        (
//                                            !TryParseTimeRange(r.Time, out _, out _) &&
//                                            NormalizeTime(r.Time) == NormalizeTime(ts.SlotTime)
//                                        )
//                                    ));

//                                if (request == null)
//                                {
//                                    commonSlots.Add(new TutorAvailableSlotDto
//                                    {
//                                        day = ts.SlotDay,
//                                        time = ts.SlotTime,
//                                        is_available = true,
//                                        availability_message = "Available",
//                                        request_type = "",
//                                        class_date = null
//                                    });

//                                    continue;
//                                }

//                                // NORMAL CLASS BLOCKS THE SLOT
//                                if (string.Equals(
//                                    request.RequestType,
//                                    "Normal",
//                                    StringComparison.OrdinalIgnoreCase))
//                                {
//                                    continue;
//                                }

//                                // RESCHEDULE / PRESCHEDULE
//                                commonSlots.Add(new TutorAvailableSlotDto
//                                {
//                                    day = ts.SlotDay,
//                                    time = ts.SlotTime,
//                                    is_available = false,
//                                    availability_message =
//                                        $"Not Available on this {request.Day}. Available onward.",
//                                    request_type = request.RequestType,
//                                    class_date = request.ClassDate
//                                });
//                            }
//                        }

//                        // REMOVE DUPLICATE SLOTS

//                        commonSlots = commonSlots
//                            .GroupBy(x => new { x.day, x.time })
//                            .Select(x => x.First())
//                            .ToList();

//                        var first = tutorSlots.First();

//                        return new
//                        {
//                            TutorId = g.Key,
//                            Tutor = first.Tutor,
//                            User = first.User,

//                            Institute = first.Institute,
//                            Grade = first.Grade,
//                            LabCompleted = first.LabCompleted,

//                            HourlyRate = first.HourlyRate,

//                            CommonSlots = commonSlots
//                        };
//                    })
//                    // PLAN FILTER: a tutor is only shown when they share
//                    // at least the number of AVAILABLE common weekly slots
//                    // required by the student's enrolled course plan
//                    // (1 slot for Normal, 2 for Fast track 8x2,
//                    //  4 for Fast track 4x4).
//                    .Where(x =>
//                        x.CommonSlots.Count(s => s.is_available) >=
//                        requiredSlotsPerWeek)
//                    .ToList();

//                // =====================================================
//                // STEP 8: GET FEEDBACK / RATINGS
//                // =====================================================

//                var tutorRatings = await db.Feedbacks
//                    .Where(f =>
//                        f.FeedbackBy == "Student" &&
//                        f.CourseId == courseId)
//                    .GroupBy(f => f.TutorId)
//                    .Select(g => new
//                    {
//                        TutorId = g.Key,
//                        AverageRating = g.Average(x => x.Rating),
//                        TotalReviews = g.Count()
//                    })
//                    .ToListAsync();

//                var ratingsLookup = tutorRatings.ToDictionary(r => r.TutorId);

//                // =====================================================
//                // STEP 9: BUILD RESULT & CALCULATE REAL ROAD TRAVEL TIME
//                // =====================================================

//                var eligibleTutors = tutorsWithCommonSlots
//                    .Select(x =>
//                    {
//                        bool hasValidLocation = TravelTimeService.IsValidCoordinate(
//                            x.Tutor.Latitude,
//                            x.Tutor.Longitude);

//                        double tutorRadius = (double)(x.Tutor.Radius ?? 0);
//                        double? straightLineKm = null;

//                        if (hasValidLocation)
//                        {
//                            straightLineKm = CalculateDistance(
//                                resolvedStudentLat,
//                                resolvedStudentLng,
//                                x.Tutor.Latitude!.Value,
//                                x.Tutor.Longitude!.Value);
//                        }

//                        return new
//                        {
//                            Item = x,
//                            HasValidLocation = hasValidLocation,
//                            TutorRadius = tutorRadius,
//                            StraightLineKm = straightLineKm
//                        };
//                    })
//                    // Keep tutors with valid coordinates within the tutor's service radius,
//                    // and retain tutors missing coordinates so the UI can show "location unavailable".
//                    .Where(e => !e.HasValidLocation || (e.StraightLineKm.HasValue && e.StraightLineKm.Value <= e.TutorRadius))
//                    .ToList();

//                var travelDestinations = eligibleTutors
//                    .Where(e => e.HasValidLocation)
//                    .Select(e => new TravelDestination(
//                        e.Item.TutorId,
//                        e.Item.Tutor.Latitude!.Value,
//                        e.Item.Tutor.Longitude!.Value))
//                    .ToList();

//                var travelEstimates = await _travelTimeService.GetDrivingTravelEstimatesAsync(
//                    resolvedStudentLat,
//                    resolvedStudentLng,
//                    travelDestinations,
//                    HttpContext?.RequestAborted ?? CancellationToken.None);

//                var result = eligibleTutors
//                    .Select(e =>
//                    {
//                        var x = e.Item;

//                        double? distanceKm = null;
//                        int? travelTimeMinutes = null;
//                        string travelStatus;
//                        string? travelMessage;

//                        if (!e.HasValidLocation)
//                        {
//                            travelStatus = "location_unavailable";
//                            travelMessage = "Tutor location is unavailable.";
//                        }
//                        else if (travelEstimates.TryGetValue(x.TutorId, out var estimate))
//                        {
//                            travelStatus = estimate.Status;
//                            travelMessage = estimate.Message;

//                            if (estimate.DistanceKm.HasValue || estimate.TravelTimeMinutes.HasValue)
//                            {
//                                distanceKm = estimate.DistanceKm;
//                                travelTimeMinutes = estimate.TravelTimeMinutes;
//                            }
//                        }
//                        else
//                        {
//                            travelStatus = "routing_error";
//                            travelMessage = "Unable to calculate road travel time right now.";
//                        }

//                        // RATINGS

//                        ratingsLookup.TryGetValue(
//                            x.TutorId,
//                            out var ratingInfo);

//                        double averageRating =
//                            ratingInfo != null
//                                ? Math.Round((double)ratingInfo.AverageRating, 1)
//                                : 0;

//                        int totalReviews =
//                            ratingInfo?.TotalReviews ?? 0;

//                        // PREVIOUS TEACHERS

//                        object tutorPreviousTeachers =
//                            previousTeachersLookup.TryGetValue(
//                                x.TutorId,
//                                out var teachers)
//                                ? (object)teachers
//                                : new List<object>();

//                        // PROGRAMMING LANGUAGES

//                        object tutorProgrammingLanguages =
//                            programmingLanguagesLookup.TryGetValue(
//                                x.TutorId,
//                                out var languages)
//                                ? (object)languages
//                                : new List<object>();

//                        return new
//                        {
//                            tutor_id = x.TutorId,
//                            tutor_name = x.User.FullName,
//                            location = string.IsNullOrWhiteSpace(x.Tutor.Location)
//                                ? (e.HasValidLocation ? null : "Location unavailable")
//                                : x.Tutor.Location,
//                            latitude = e.HasValidLocation ? x.Tutor.Latitude : (double?)null,
//                            longitude = e.HasValidLocation ? x.Tutor.Longitude : (double?)null,
//                            is_location_available = e.HasValidLocation,

//                            distance = distanceKm,
//                            distance_km = distanceKm,
//                            straight_line_distance_km = e.StraightLineKm.HasValue
//                                ? Math.Round(e.StraightLineKm.Value, 2)
//                                : (double?)null,
//                            travel_time_minutes = travelTimeMinutes,
//                            travel_mode = "driving",
//                            travel_status = travelStatus,
//                            travel_message = travelMessage,
//                            tutor_radius = e.TutorRadius,

//                            institute = x.Institute,
//                            grade = x.Grade,

//                            // NEW FIELDS
//                            lab_completed = x.LabCompleted,
//                            previous_teachers = (object)tutorPreviousTeachers,
//                            programming_languages = (object)tutorProgrammingLanguages,

//                            hourly_rate = x.HourlyRate,
//                            // Existing Tutor table columns; no schema change required.
//                            qualification = x.Tutor.Qualification,
//                            experience = x.Tutor.Experience,

//                            average_rating = averageRating,
//                            total_reviews = totalReviews,

//                            common_slots = x.CommonSlots
//                        };
//                    })
//                    .ToList();

//                // =====================================================
//                // STEP 10: SORT
//                // =====================================================

//                switch (sortBy)
//                {
//                    case "institute":
//                        result = result
//                            .OrderBy(x => x.institute ?? "")
//                            .ThenByDescending(x => x.average_rating)
//                            .ThenBy(x => x.distance ?? x.straight_line_distance_km ?? double.MaxValue)
//                            .ToList();
//                        break;

//                    case "feedback":
//                        result = result
//                            .OrderByDescending(x => x.average_rating)
//                            .ThenByDescending(x => x.total_reviews)
//                            .ThenBy(x => x.distance ?? x.straight_line_distance_km ?? double.MaxValue)
//                            .ToList();
//                        break;

//                    case "grade":
//                        result = result
//                            .OrderBy(x => GetGradeOrder(x.grade))
//                            .ThenByDescending(x => x.average_rating)
//                            .ThenBy(x => x.distance ?? x.straight_line_distance_km ?? double.MaxValue)
//                            .ToList();
//                        break;

//                    case "fee":
//                        result = result
//                            .OrderBy(x => x.hourly_rate)
//                            .ThenByDescending(x => x.average_rating)
//                            .ThenBy(x => x.distance ?? x.straight_line_distance_km ?? double.MaxValue)
//                            .ToList();
//                        break;

//                    default:
//                        result = result
//                            .OrderByDescending(x => x.average_rating)
//                            .ThenByDescending(x => x.total_reviews)
//                            .ThenBy(x => x.distance ?? x.straight_line_distance_km ?? double.MaxValue)
//                            .ToList();
//                        break;
//                }

//                // =====================================================
//                // STEP 11: NO RESULT
//                // =====================================================

//                if (result.Count == 0)
//                {
//                    return NotFound(new
//                    {
//                        message =
//                            "No approved Visiting tutors available in your area for this course."
//                    });
//                }

//                // =====================================================
//                // STEP 12: FINAL RESPONSE
//                // =====================================================

//                return Ok(new
//                {
//                    sort_by = sortBy,
//                    course_id = courseId,
//                    teaching_mode = "Visiting",
//                    plan_type = enrolledPlanType,
//                    required_slots_per_week = requiredSlotsPerWeek,
//                    student_location = new
//                    {
//                        location = student.Location,
//                        latitude = resolvedStudentLat,
//                        longitude = resolvedStudentLng
//                    },
//                    total_tutors = result.Count,
//                    tutors = result
//                });
//            }
//            catch (Exception ex)
//            {
//                Console.WriteLine(
//                    "SEARCH VISITING TUTOR ERROR: " + ex.ToString());

//                return StatusCode(500, new
//                {
//                    message =
//                        "An error occurred while searching Visiting tutors.",
//                    error = ex.Message
//                });
//            }
//        }

//        // =============================================================
//        // COMPARE TUTORS  (Compare Tutors feature)
//        // -------------------------------------------------------------
//        // Returns the real tutor details needed by the Flutter
//        // "Compare Tutors" screen for 2 or 3 tutors of the SAME course,
//        // so a student can review them side by side before selecting.
//        //
//        // Existing tables / columns only - no schema change:
//        //   Tutor        : tutor_id, qualification, experience, location,
//        //                  latitude, longitude, radius, teaching_mode, status
//        //   Users        : full_name, account_status
//        //   Tutor_Course : institute, grade, lab_completed
//        //   Tutor_Course_Rate : hourly_rate
//        //   Feedback     : rating -> average_rating / total_reviews
//        // =============================================================

//        [Authorize]
//        [HttpGet("compare-tutors")]
//        public async Task<IActionResult> CompareTutors([FromQuery] int courseId, [FromQuery] string? tutorIds = null)
//        {
//            try
//            {
//                const int MinCompare = 2;
//                const int MaxCompare = 3;

//                // ---------- STEP 1: VERIFY STUDENT ----------

//                var userIdClaim = User.FindFirst(ClaimTypes.NameIdentifier);

//                if (userIdClaim == null ||
//                    !int.TryParse(userIdClaim.Value, out int userId))
//                {
//                    return Unauthorized(new { message = "Invalid token or user ID." });
//                }

//                var student = await db.Students
//                    .AsNoTracking()
//                    .FirstOrDefaultAsync(s => s.UserId == userId);

//                if (student == null)
//                {
//                    return Unauthorized(new { message = "Student account not found." });
//                }

//                // ---------- STEP 2: VALIDATE COURSE ----------

//                if (courseId <= 0)
//                {
//                    return BadRequest(new { message = "A valid course is required." });
//                }

//                var course = await db.Courses
//                    .AsNoTracking()
//                    .Where(c => c.CourseId == courseId)
//                    .Select(c => new
//                    {
//                        c.CourseId,
//                        c.CourseTitle,
//                        c.HasLabComponent
//                    })
//                    .FirstOrDefaultAsync();

//                if (course == null)
//                {
//                    return NotFound(new { message = "Course not found." });
//                }

//                // ---------- STEP 3: READ THE SELECTED TUTOR IDS ----------
//                // Accepts "3,7,9" (comma / semicolon / pipe / space separated).

//                var selectedIds = new List<int>();

//                if (!string.IsNullOrWhiteSpace(tutorIds))
//                {
//                    foreach (var part in tutorIds.Split(
//                        new[] { ',', ';', '|', ' ' },
//                        StringSplitOptions.RemoveEmptyEntries))
//                    {
//                        if (int.TryParse(part.Trim(), out int parsedId) &&
//                            parsedId > 0 &&
//                            !selectedIds.Contains(parsedId))
//                        {
//                            selectedIds.Add(parsedId);
//                        }
//                    }
//                }

//                if (selectedIds.Count < MinCompare)
//                {
//                    return BadRequest(new
//                    {
//                        message = "Select at least 2 tutors to compare.",
//                        minimum = MinCompare,
//                        selected = selectedIds.Count
//                    });
//                }

//                if (selectedIds.Count > MaxCompare)
//                {
//                    return BadRequest(new
//                    {
//                        message = "You can compare a maximum of 3 tutors.",
//                        maximum = MaxCompare,
//                        selected = selectedIds.Count
//                    });
//                }

//                // ---------- STEP 4: TUTOR DETAILS FOR THIS COURSE ----------

//                var tutorRows = await
//                (
//                    from t in db.Tutors.AsNoTracking()

//                    join u in db.Users.AsNoTracking()
//                        on t.UserId equals u.UserId

//                    join tc in db.TutorCourses.AsNoTracking()
//                        on t.TutorId equals tc.TutorId

//                    join rate in db.TutorCourseRates.AsNoTracking()
//                        on new { t.TutorId, CourseId = courseId }
//                        equals new { rate.TutorId, rate.CourseId }
//                        into rates

//                    from rate in rates.DefaultIfEmpty()

//                    where
//                        selectedIds.Contains(t.TutorId) &&
//                        tc.CourseId == courseId &&
//                        tc.GradeVerificationStatus != "Rejected" &&
//                        (t.Status == "Approved" || t.Status == "Active") &&
//                        u.AccountStatus == "Active"

//                    select new
//                    {
//                        TutorId = t.TutorId,
//                        TutorName = u.FullName,
//                        Qualification = t.Qualification,
//                        Experience = t.Experience,
//                        TeachingMode = t.TeachingMode,
//                        TutorStatus = t.Status,
//                        Location = t.Location,
//                        Latitude = t.Latitude,
//                        Longitude = t.Longitude,
//                        Radius = t.Radius,

//                        Institute = tc.Institute,
//                        Grade = tc.Grade,
//                        LabCompleted = tc.LabCompleted,
//                        GradeVerificationStatus = tc.GradeVerificationStatus,

//                        HourlyRate = rate == null
//                            ? (decimal?)null
//                            : rate.HourlyRate
//                    }
//                ).ToListAsync();

//                // One row per tutor (a tutor can have more than one rate row).
//                var tutors = tutorRows
//                    .GroupBy(x => x.TutorId)
//                    .Select(g => g.First())
//                    .ToList();

//                if (tutors.Count < MinCompare)
//                {
//                    return NotFound(new
//                    {
//                        message = "The selected tutors are not available for this course.",
//                        found = tutors.Count,
//                        minimum = MinCompare
//                    });
//                }

//                var tutorIdList = tutors.Select(x => x.TutorId).ToList();

//                // ---------- STEP 5: RATINGS / REVIEWS ----------

//                var ratings = await db.Feedbacks
//                    .AsNoTracking()
//                    .Where(f =>
//                        f.FeedbackBy == "Student" &&
//                        f.CourseId == courseId &&
//                        f.Rating.HasValue &&
//                        f.TutorId.HasValue &&
//                        tutorIdList.Contains(f.TutorId.Value))
//                    .GroupBy(f => f.TutorId)
//                    .Select(g => new
//                    {
//                        TutorId = g.Key,
//                        // AVG over the nullable column; null ratings are
//                        // already filtered out above.
//                        AverageRating = g.Average(x => x.Rating),
//                        TotalReviews = g.Count()
//                    })
//                    .ToListAsync();

//                var ratingsLookup = ratings
//                    .Where(r => r.TutorId.HasValue)
//                    .ToDictionary(r => r.TutorId!.Value);

//                // ---------- STEP 6: DISTANCE (existing TravelTimeService) ----------

//                double? studentLat = student.Latitude;
//                double? studentLng = student.Longitude;

//                bool hasStudentLocation =
//                    studentLat.HasValue &&
//                    studentLng.HasValue &&
//                    TravelTimeService.IsValidCoordinate(studentLat, studentLng);

//                var destinations = new List<TravelDestination>();

//                if (hasStudentLocation)
//                {
//                    foreach (var t in tutors)
//                    {
//                        if (TravelTimeService.IsValidCoordinate(t.Latitude, t.Longitude))
//                        {
//                            destinations.Add(new TravelDestination(
//                                t.TutorId,
//                                t.Latitude!.Value,
//                                t.Longitude!.Value));
//                        }
//                    }
//                }

//                var travelEstimates = new Dictionary<int, TravelEstimateResult>();

//                if (hasStudentLocation && destinations.Count > 0)
//                {
//                    try
//                    {
//                        travelEstimates =
//                            await _travelTimeService.GetDrivingTravelEstimatesAsync(
//                                studentLat!.Value,
//                                studentLng!.Value,
//                                destinations,
//                                HttpContext?.RequestAborted ?? CancellationToken.None);
//                    }
//                    catch
//                    {
//                        // Travel time is optional for comparison - never fail
//                        // the screen because the routing provider is down.
//                        travelEstimates = new Dictionary<int, TravelEstimateResult>();
//                    }
//                }

//                // ---------- STEP 7: BUILD THE COMPARISON PAYLOAD ----------

//                var result = tutors
//                    .Select(t =>
//                    {
//                        bool hasTutorLocation = TravelTimeService.IsValidCoordinate(
//                            t.Latitude,
//                            t.Longitude);

//                        double? distanceKm = null;
//                        int? travelTimeMinutes = null;
//                        double? straightLineKm = null;
//                        string travelStatus;
//                        string travelMessage;

//                        if (!hasTutorLocation)
//                        {
//                            travelStatus = "location_unavailable";
//                            travelMessage = "Tutor location is unavailable.";
//                        }
//                        else if (!hasStudentLocation)
//                        {
//                            travelStatus = "location_unavailable";
//                            travelMessage = "Your location is not available.";
//                        }
//                        else
//                        {
//                            straightLineKm = Math.Round(
//                                CalculateDistance(
//                                    studentLat!.Value,
//                                    studentLng!.Value,
//                                    t.Latitude!.Value,
//                                    t.Longitude!.Value),
//                                2);

//                            if (travelEstimates.TryGetValue(t.TutorId, out var estimate))
//                            {
//                                travelStatus = estimate.Status;
//                                travelMessage = estimate.Message ?? string.Empty;

//                                if (estimate.DistanceKm.HasValue || estimate.TravelTimeMinutes.HasValue)
//                                {
//                                    distanceKm = estimate.DistanceKm;
//                                    travelTimeMinutes = estimate.TravelTimeMinutes;
//                                }
//                            }
//                            else
//                            {
//                                travelStatus = "routing_error";
//                                travelMessage = "Unable to calculate road travel time right now.";
//                            }
//                        }

//                        ratingsLookup.TryGetValue(t.TutorId, out var ratingInfo);

//                        double averageRating = Math.Round(
//                            ratingInfo?.AverageRating ?? 0,
//                            1);

//                        int totalReviews = ratingInfo?.TotalReviews ?? 0;

//                        return new
//                        {
//                            tutor_id = t.TutorId,
//                            tutor_name = t.TutorName,

//                            // The schema has no profile-picture column, so the
//                            // app keeps drawing its existing initials avatar.
//                            profile_picture_url = (string?)null,

//                            qualification = t.Qualification,
//                            experience = t.Experience,
//                            hourly_rate = t.HourlyRate,
//                            teaching_mode = t.TeachingMode,
//                            tutor_status = t.TutorStatus,

//                            institute = t.Institute,
//                            grade = t.Grade,
//                            lab_completed = t.LabCompleted,
//                            grade_verification_status = t.GradeVerificationStatus,

//                            location = string.IsNullOrWhiteSpace(t.Location)
//                                ? (hasTutorLocation ? (string?)null : "Location unavailable")
//                                : t.Location,

//                            latitude = hasTutorLocation ? t.Latitude : (double?)null,
//                            longitude = hasTutorLocation ? t.Longitude : (double?)null,
//                            is_location_available = hasTutorLocation,
//                            tutor_radius = t.Radius,

//                            distance_km = distanceKm,
//                            straight_line_distance_km = straightLineKm,
//                            travel_time_minutes = travelTimeMinutes,
//                            travel_mode = "driving",
//                            travel_status = travelStatus,
//                            travel_message = travelMessage,

//                            average_rating = averageRating,
//                            total_reviews = totalReviews
//                        };
//                    })
//                    .OrderBy(x => selectedIds.IndexOf(x.tutor_id))
//                    .ToList();

//                var foundIds = result.Select(x => x.tutor_id).ToList();

//                var missingIds = selectedIds
//                    .Where(id => !foundIds.Contains(id))
//                    .ToList();

//                // ---------- STEP 8: RESPONSE ----------

//                return Ok(new
//                {
//                    course_id = course.CourseId,
//                    course_title = course.CourseTitle,
//                    has_lab_component = course.HasLabComponent,

//                    minimum_required = MinCompare,
//                    maximum_allowed = MaxCompare,
//                    total_tutors = result.Count,
//                    missing_tutor_ids = missingIds,

//                    student_location_available = hasStudentLocation,
//                    student_location = new
//                    {
//                        location = student.Location,
//                        latitude = studentLat,
//                        longitude = studentLng
//                    },

//                    tutors = result
//                });
//            }
//            catch (Exception ex)
//            {
//                Console.WriteLine("COMPARE TUTORS ERROR: " + ex.ToString());

//                return StatusCode(500, new
//                {
//                    message = "An error occurred while comparing tutors.",
//                    error = ex.Message
//                });
//            }
//        }

//        // =============================================================
//        // TUTOR PROFILE  (used by "View Profile" on the Compare screen)
//        // -------------------------------------------------------------
//        // Read-only detail view built from existing tables:
//        // Tutor, Users, Tutor_Course, Tutor_Course_Rate, Feedback,
//        // Tutor_Previous_Teacher, Tutor_Course_Programming_Language.
//        // =============================================================

//        [Authorize]
//        [HttpGet("tutor-profile/{tutorId:int}")]
//        public async Task<IActionResult> GetTutorProfile(int tutorId, [FromQuery] int? courseId = null)
//        {
//            try
//            {
//                // ---------- STEP 1: VERIFY STUDENT ----------

//                var userIdClaim = User.FindFirst(ClaimTypes.NameIdentifier);

//                if (userIdClaim == null ||
//                    !int.TryParse(userIdClaim.Value, out int userId))
//                {
//                    return Unauthorized(new { message = "Invalid token or user ID." });
//                }

//                var student = await db.Students
//                    .AsNoTracking()
//                    .FirstOrDefaultAsync(s => s.UserId == userId);

//                if (student == null)
//                {
//                    return Unauthorized(new { message = "Student account not found." });
//                }

//                // ---------- STEP 2: TUTOR ----------

//                var tutor = await
//                (
//                    from t in db.Tutors.AsNoTracking()

//                    join u in db.Users.AsNoTracking()
//                        on t.UserId equals u.UserId

//                    where
//                        t.TutorId == tutorId &&
//                        (t.Status == "Approved" || t.Status == "Active") &&
//                        u.AccountStatus == "Active"

//                    select new
//                    {
//                        t.TutorId,
//                        TutorName = u.FullName,
//                        t.Qualification,
//                        t.Experience,
//                        t.TeachingMode,
//                        t.Status,
//                        t.Location,
//                        t.Latitude,
//                        t.Longitude,
//                        t.Radius
//                    }
//                ).FirstOrDefaultAsync();

//                if (tutor == null)
//                {
//                    return NotFound(new { message = "Tutor not found." });
//                }

//                // ---------- STEP 3: COURSES + FEES ----------

//                var courses = await
//                (
//                    from tc in db.TutorCourses.AsNoTracking()

//                    join c in db.Courses.AsNoTracking()
//                        on tc.CourseId equals c.CourseId

//                    join rate in db.TutorCourseRates.AsNoTracking()
//                        on new { tc.TutorId, tc.CourseId }
//                        equals new { rate.TutorId, rate.CourseId }
//                        into rates

//                    from rate in rates.DefaultIfEmpty()

//                    where
//                        tc.TutorId == tutorId &&
//                        tc.GradeVerificationStatus != "Rejected"

//                    orderby c.CourseTitle

//                    select new
//                    {
//                        course_id = c.CourseId,
//                        course_title = c.CourseTitle,
//                        hourly_rate = rate == null ? (decimal?)null : rate.HourlyRate,
//                        grade = tc.Grade,
//                        institute = tc.Institute,
//                        is_completed = tc.IsCompleted,
//                        completed_date = tc.CompletedDate,
//                        lab_completed = tc.LabCompleted,
//                        verification_status = tc.GradeVerificationStatus
//                    }
//                ).ToListAsync();

//                // ---------- STEP 4: RATINGS / REVIEWS ----------

//                var feedbacks = await db.Feedbacks
//                    .AsNoTracking()
//                    .Where(f =>
//                        f.TutorId == tutorId &&
//                        f.FeedbackBy == "Student")
//                    .OrderByDescending(f => f.FeedbackDate)
//                    .Select(f => new
//                    {
//                        f.FeedbackId,
//                        f.Rating,
//                        f.Comment,
//                        f.FeedbackDate,
//                        f.CourseId
//                    })
//                    .ToListAsync();

//                var ratedFeedbacks = feedbacks
//                    .Where(f => f.Rating.HasValue)
//                    .ToList();

//                double averageRating = ratedFeedbacks.Count > 0
//                    ? Math.Round(ratedFeedbacks.Average(f => f.Rating!.Value), 1)
//                    : 0;

//                int totalReviews = ratedFeedbacks.Count;

//                double courseAverageRating = 0;
//                int courseTotalReviews = 0;

//                if (courseId.HasValue)
//                {
//                    var scoped = ratedFeedbacks
//                        .Where(f => f.CourseId == courseId.Value)
//                        .ToList();

//                    courseTotalReviews = scoped.Count;

//                    courseAverageRating = scoped.Count > 0
//                        ? Math.Round(scoped.Average(f => f.Rating!.Value), 1)
//                        : 0;
//                }

//                // ---------- STEP 5: PREVIOUS TEACHERS ----------

//                var previousTeachers = await db.TutorPreviousTeachers
//                    .AsNoTracking()
//                    .Where(x =>
//                        x.TutorId == tutorId &&
//                        (!courseId.HasValue ||
//                         x.CourseId == null ||
//                         x.CourseId == courseId.Value))
//                    .Select(x => new
//                    {
//                        previous_teacher_id = x.PreviousTeacherId,
//                        teacher_name = x.TeacherName,
//                        institute = x.Institute,
//                        course_id = x.CourseId,
//                        study_year = x.StudyYear,
//                        description = x.Description
//                    })
//                    .ToListAsync();

//                // ---------- STEP 6: PROGRAMMING LANGUAGES ----------

//                var languages = await
//                (
//                    from tpl in db.TutorCourseProgrammingLanguages.AsNoTracking()

//                    join pl in db.ProgrammingLanguages.AsNoTracking()
//                        on tpl.LanguageId equals pl.LanguageId

//                    where
//                        tpl.TutorId == tutorId &&
//                        pl.Status == true &&
//                        (!courseId.HasValue || tpl.CourseId == courseId.Value)

//                    select new
//                    {
//                        course_id = tpl.CourseId,
//                        language_id = pl.LanguageId,
//                        language_name = pl.LanguageName
//                    }
//                ).ToListAsync();

//                // ---------- STEP 7: STUDENT REVIEWS ----------

//                var reviews = feedbacks
//                    .Where(f =>
//                        f.Rating.HasValue &&
//                        !string.IsNullOrWhiteSpace(f.Comment))
//                    .Take(10)
//                    .Select(f => new
//                    {
//                        rating = f.Rating,
//                        comment = f.Comment,
//                        feedback_date = f.FeedbackDate,
//                        course_id = f.CourseId
//                    })
//                    .ToList();

//                // ---------- STEP 8: RESPONSE ----------

//                return Ok(new
//                {
//                    tutor_id = tutor.TutorId,
//                    tutor_name = tutor.TutorName,

//                    // No profile-picture column exists in the schema; the app
//                    // keeps using its initials avatar.
//                    profile_picture_url = (string?)null,

//                    qualification = tutor.Qualification,
//                    experience = tutor.Experience,
//                    teaching_mode = tutor.TeachingMode,
//                    tutor_status = tutor.Status,

//                    location = tutor.Location,
//                    latitude = tutor.Latitude,
//                    longitude = tutor.Longitude,
//                    tutor_radius = tutor.Radius,

//                    average_rating = averageRating,
//                    total_reviews = totalReviews,

//                    selected_course_id = courseId,
//                    selected_course_rating = courseAverageRating,
//                    selected_course_total_reviews = courseTotalReviews,

//                    courses = courses,
//                    previous_teachers = previousTeachers,
//                    programming_languages = languages,
//                    reviews = reviews
//                });
//            }
//            catch (Exception ex)
//            {
//                Console.WriteLine("TUTOR PROFILE ERROR: " + ex.ToString());

//                return StatusCode(500, new
//                {
//                    message = "An error occurred while loading the tutor profile.",
//                    error = ex.Message
//                });
//            }
//        }

//        [Authorize]
//        [HttpGet("search-non-visiting-tutors")]
//        public async Task<IActionResult> SearchNonVisitingTutors(int courseId, string sortBy = "feedback")
//        {
//            try
//            {
//                // =====================================================
//                // STEP 0: VERIFY STUDENT
//                // =====================================================

//                var userIdClaim = User.FindFirst(
//                    System.Security.Claims.ClaimTypes.NameIdentifier);

//                if (userIdClaim == null ||
//                    !int.TryParse(userIdClaim.Value, out int userId))
//                {
//                    return Unauthorized(new
//                    {
//                        message = "Invalid token or user ID."
//                    });
//                }

//                var student = await db.Students
//                    .FirstOrDefaultAsync(s => s.UserId == userId);

//                if (student == null)
//                {
//                    return Unauthorized(new
//                    {
//                        message = "Student account not found."
//                    });
//                }

//                int studentId = student.StudentId;

//                // =====================================================
//                // STEP 1: VALIDATE COURSE
//                // =====================================================

//                var selectedCourseTitle = await db.Courses
//                    .Where(c => c.CourseId == courseId)
//                    .Select(c => c.CourseTitle)
//                    .FirstOrDefaultAsync();
//                var courseExists = selectedCourseTitle != null;

//                if (!courseExists)
//                {
//                    return NotFound(new
//                    {
//                        message = "Course not found."
//                    });
//                }

//                // =====================================================
//                // STEP 1.5: LOAD STUDENT'S ENROLLED COURSE PLAN
//                //
//                // The plan saved at enrollment decides how many common
//                // weekly slots a tutor must share with the student
//                // before the tutor is shown in the results:
//                //
//                //   1   -> Normal       16 weeks x 1 class/week -> 1 slot
//                //   2   -> Accelerated   8 weeks x 2 classes/week -> 2 slots
//                //   4   -> Accelerated   4 weeks x 4 classes/week -> 4 slots
//                // =====================================================

//                var enrollment = await db.StudentCourses
//                    .AsNoTracking()
//                    .FirstOrDefaultAsync(sc =>
//                        sc.StudentId == studentId &&
//                        sc.CourseId == courseId);

//                int requiredSlotsPerWeek =
//                    enrollment?.SelectedClassesPerWeek ?? 1;

//                if (requiredSlotsPerWeek < 1)
//                {
//                    requiredSlotsPerWeek = 1;
//                }

//                string enrolledPlanType =
//                    enrollment?.SelectedPlanType ?? "Normal";

//                // =====================================================
//                // STEP 2: NORMALIZE SORT
//                // =====================================================

//                sortBy = (sortBy ?? "feedback").Trim().ToLower();

//                var validSortOptions = new[]
//                {
//                    "institute", "feedback", "grade", "fee"
//                };

//                if (!validSortOptions.Contains(sortBy))
//                {
//                    sortBy = "feedback";
//                }

//                // =====================================================
//                // STEP 3: LOAD STUDENT SCHEDULES
//                // =====================================================

//                var studentSchedules = await db.StudentSchedules
//                    .Where(x => x.StudentId == studentId)
//                    .ToListAsync();

//                if (studentSchedules.Count == 0)
//                {
//                    return NotFound(new
//                    {
//                        message = "Student has no schedules defined."
//                    });
//                }

//                // =====================================================
//                // STEP 4: LOAD ACCEPTED REQUESTS
//                // =====================================================

//                var acceptedRequests = await db.Requests
//                    .Where(r => r.Status == "Accepted")
//                    .Select(r => new
//                    {
//                        r.TutorId,
//                        r.Day,
//                        r.Time,
//                        r.RequestType,
//                        r.ClassDate
//                    })
//                    .ToListAsync();

//                // =====================================================
//                // STEP 5: LOAD ACTIVE LT ROOMS
//                // =====================================================

//                var ltRooms = await db.LtRooms
//                    .Where(r => r.Status == "Active")
//                    .Select(r => new
//                    {
//                        r.LtRoomId,
//                        r.RoomName,
//                        r.Capacity,
//                        r.Status
//                    })
//                    .ToListAsync();

//                // =====================================================
//                // STEP 5.1: LOAD LT ROOM SCHEDULES
//                // =====================================================

//                var ltRoomSchedules = await db.LtRoomSchedules
//                    .Where(x => x.Status == "Available")
//                    .ToListAsync();

//                // =====================================================
//                // STEP 5.2: LOAD ACTIVE LT BOOKINGS
//                // =====================================================

//                var ltBookings = await db.LtRoomBookings
//                    .Where(x => x.Status == "Booked")
//                    .Select(x => new
//                    {
//                        x.LtBookingId,
//                        x.LtRoomId,
//                        x.TutorId,
//                        x.CourseId,
//                        x.StudyGroupId,
//                        x.Day,
//                        x.StartTime,
//                        x.EndTime,
//                        x.ClassDate,
//                        x.Status
//                    })
//                    .ToListAsync();

//                // =====================================================
//                // STEP 5.3: LOAD NON-VISITING TUTOR SCHEDULES
//                // =====================================================

//                var allTutorSchedules =
//                    await
//                    (
//                        from sch in db.Schedules

//                        join t in db.Tutors
//                            on sch.TutorId equals t.TutorId

//                        join u in db.Users
//                            on t.UserId equals u.UserId

//                        join tc in db.TutorCourses
//                            on new
//                            {
//                                TutorId = t.TutorId,
//                                CourseId = courseId
//                            }
//                            equals new
//                            {
//                                TutorId = tc.TutorId,
//                                CourseId = tc.CourseId
//                            }

//                        join tcr in db.TutorCourseRates
//                            on new
//                            {
//                                TutorId = t.TutorId,
//                                CourseId = courseId
//                            }
//                            equals new
//                            {
//                                TutorId = tcr.TutorId,
//                                CourseId = tcr.CourseId
//                            }

//                        where
//                            tc.CourseId == courseId &&
//                            t.TeachingMode == "Non-Visiting" &&
//                            (t.Status == "Approved" || t.Status == "Active")

//                        select new
//                        {
//                            TutorId = t.TutorId,
//                            Tutor = t,
//                            User = u,

//                            Institute = tc.Institute,
//                            Grade = tc.Grade,

//                            // NEW: LAB COMPLETION
//                            LabCompleted = tc.LabCompleted,

//                            HourlyRate = tcr.HourlyRate,

//                            SlotDay = sch.Day,
//                            SlotTime = sch.Time
//                        }
//                    )
//                    .ToListAsync();

//                // =====================================================
//                // STEP 5.4: LOAD PREVIOUS TEACHERS
//                // =====================================================

//                var previousTeachers = await db.TutorPreviousTeachers
//                    .Where(x =>
//                        x.CourseId == courseId ||
//                        x.CourseId == null)
//                    .Select(x => new
//                    {
//                        x.TutorId,
//                        previous_teacher_id = x.PreviousTeacherId,
//                        teacher_name = x.TeacherName,
//                        institute = x.Institute,
//                        course_id = x.CourseId,
//                        study_year = x.StudyYear,
//                        description = x.Description
//                    })
//                    .ToListAsync();

//                var previousTeachersLookup = previousTeachers
//                    .GroupBy(x => x.TutorId)
//                    .ToDictionary(
//                        g => g.Key,
//                        g => g.Select(x => (object)new
//                        {
//                            x.previous_teacher_id,
//                            x.teacher_name,
//                            x.institute,
//                            x.course_id,
//                            x.study_year,
//                            x.description
//                        }).ToList());

//                // =====================================================
//                // STEP 5.5: LOAD PROGRAMMING LANGUAGES
//                // =====================================================

//                var programmingLanguages =
//                    await
//                    (
//                        from tpl in db.TutorCourseProgrammingLanguages

//                        join pl in db.ProgrammingLanguages
//                            on tpl.LanguageId equals pl.LanguageId

//                        where
//                            tpl.CourseId == courseId &&
//                            pl.Status == true

//                        select new
//                        {
//                            tpl.TutorId,
//                            language_id = pl.LanguageId,
//                            language_name = pl.LanguageName
//                        }
//                    )
//                    .ToListAsync();

//                var programmingLanguagesLookup = programmingLanguages
//                    .GroupBy(x => x.TutorId)
//                    .ToDictionary(
//                        g => g.Key,
//                        g => g.Select(x => (object)new
//                        {
//                            x.language_id,
//                            x.language_name
//                        }).ToList());

//                Console.WriteLine(
//                    $"NON-VISITING TUTOR SLOTS: {allTutorSchedules.Count}");

//                // =====================================================
//                // STEP 6: FIND COMMON SLOTS
//                // =====================================================

//                var tutorsWithCommonSlots = allTutorSchedules
//                    .GroupBy(x => x.TutorId)
//                    .Select(g =>
//                    {
//                        var tutorSlots = g.ToList();

//                        var commonSlots = new List<TutorAvailableSlotDto>();

//                        foreach (var ts in tutorSlots)
//                        {
//                            foreach (var ss in studentSchedules)
//                            {
//                                // CHECK DAY

//                                if (NormalizeDay(ts.SlotDay) !=
//                                    NormalizeDay(ss.Day))
//                                {
//                                    continue;
//                                }

//                                // CHECK TIME

//                                if (NormalizeTime(ts.SlotTime) !=
//                                    NormalizeTime(ss.Time))
//                                {
//                                    continue;
//                                }

//                                // PARSE TIME

//                                if (!TryParseTimeRange(
//                                    ts.SlotTime,
//                                    out TimeSpan tutorStartTime,
//                                    out TimeSpan tutorEndTime))
//                                {
//                                    continue;
//                                }

//                                // CHECK ACCEPTED REQUEST OVERLAP

//                                var request = acceptedRequests.FirstOrDefault(r =>
//                                    r.TutorId == ts.TutorId &&
//                                    NormalizeDay(r.Day) == NormalizeDay(ts.SlotDay) &&
//                                    (
//                                        (
//                                            TryParseTimeRange(
//                                                r.Time,
//                                                out TimeSpan requestStartTime,
//                                                out TimeSpan requestEndTime)
//                                            &&
//                                            IsTimeOverlapping(
//                                                tutorStartTime,
//                                                tutorEndTime,
//                                                TimeOnly.FromTimeSpan(requestStartTime),
//                                                TimeOnly.FromTimeSpan(requestEndTime))
//                                        )
//                                        ||
//                                        (
//                                            !TryParseTimeRange(r.Time, out _, out _) &&
//                                            NormalizeTime(r.Time) == NormalizeTime(ts.SlotTime)
//                                        )
//                                    ));

//                                // NORMAL CLASS BLOCKS SLOT

//                                if (request != null &&
//                                    string.Equals(
//                                        request.RequestType,
//                                        "Normal",
//                                        StringComparison.OrdinalIgnoreCase))
//                                {
//                                    continue;
//                                }

//                                // =================================================
//                                // FIND AVAILABLE LT ROOM
//                                // =================================================

//                                var availableLtRoom = ltRooms
//                                    .Select(room =>
//                                    {
//                                        var roomSchedules = ltRoomSchedules
//                                            .Where(ls =>
//                                                ls.LtRoomId == room.LtRoomId &&
//                                                NormalizeDay(ls.Day) ==
//                                                    NormalizeDay(ts.SlotDay) &&
//                                                NormalizeTime(ls.Time) ==
//                                                    NormalizeTime(ts.SlotTime))
//                                            .ToList();

//                                        if (!roomSchedules.Any())
//                                        {
//                                            return null;
//                                        }

//                                        int bookedCount = ltBookings.Count(b =>
//                                            b.LtRoomId == room.LtRoomId &&
//                                            NormalizeDay(b.Day) ==
//                                                NormalizeDay(ts.SlotDay) &&
//                                            IsTimeOverlapping(
//                                                tutorStartTime,
//                                                tutorEndTime,
//                                                b.StartTime,
//                                                b.EndTime));

//                                        int capacity =
//                                            room.Capacity > 0
//                                                ? room.Capacity
//                                                : 3;

//                                        if (bookedCount >= capacity)
//                                        {
//                                            return null;
//                                        }

//                                        return new
//                                        {
//                                            LtRoomId = room.LtRoomId,
//                                            RoomName = room.RoomName,
//                                            Capacity = capacity,
//                                            BookedCount = bookedCount,
//                                            RemainingCapacity =
//                                                capacity - bookedCount
//                                        };
//                                    })
//                                    .FirstOrDefault(x => x != null);

//                                // NO AVAILABLE LT ROOM

//                                if (availableLtRoom == null)
//                                {
//                                    continue;
//                                }

//                                // =================================================
//                                // RESCHEDULE / PRESCHEDULE
//                                // =================================================

//                                if (request != null)
//                                {
//                                    commonSlots.Add(
//                                        new TutorAvailableSlotDto
//                                        {
//                                            day = ts.SlotDay,
//                                            time = ts.SlotTime,

//                                            is_available = false,

//                                            availability_message =
//                                                $"Available in {availableLtRoom.RoomName}. " +
//                                                $"{availableLtRoom.RemainingCapacity} " +
//                                                "LT place(s) remaining.",

//                                            request_type = request.RequestType,
//                                            class_date = request.ClassDate,

//                                            lt_room_id =
//                                                availableLtRoom.LtRoomId,

//                                            lt_room_name =
//                                                availableLtRoom.RoomName,

//                                            lt_room_capacity =
//                                                availableLtRoom.Capacity,

//                                            lt_booked_count =
//                                                availableLtRoom.BookedCount,

//                                            lt_remaining_capacity =
//                                                availableLtRoom.RemainingCapacity
//                                        });

//                                    continue;
//                                }

//                                // =================================================
//                                // AVAILABLE SLOT
//                                // =================================================

//                                commonSlots.Add(
//                                    new TutorAvailableSlotDto
//                                    {
//                                        day = ts.SlotDay,
//                                        time = ts.SlotTime,

//                                        is_available = true,

//                                        availability_message =
//                                            $"Available in {availableLtRoom.RoomName}. " +
//                                            $"{availableLtRoom.RemainingCapacity} " +
//                                            "LT place(s) remaining.",

//                                        request_type = "",
//                                        class_date = null,

//                                        lt_room_id =
//                                            availableLtRoom.LtRoomId,

//                                        lt_room_name =
//                                            availableLtRoom.RoomName,

//                                        lt_room_capacity =
//                                            availableLtRoom.Capacity,

//                                        lt_booked_count =
//                                            availableLtRoom.BookedCount,

//                                        lt_remaining_capacity =
//                                            availableLtRoom.RemainingCapacity
//                                    });
//                            }
//                        }

//                        // REMOVE DUPLICATE SLOTS

//                        commonSlots = commonSlots
//                            .GroupBy(x => new { x.day, x.time })
//                            .Select(x => x.First())
//                            .ToList();

//                        var first = tutorSlots.First();

//                        return new
//                        {
//                            TutorId = g.Key,

//                            Tutor = first.Tutor,
//                            User = first.User,

//                            Institute = first.Institute,
//                            Grade = first.Grade,

//                            // NEW
//                            LabCompleted = first.LabCompleted,

//                            HourlyRate = first.HourlyRate,

//                            CommonSlots = commonSlots
//                        };
//                    })
//                    // PLAN FILTER: a tutor is only shown when they share
//                    // at least the number of AVAILABLE common weekly slots
//                    // required by the student's enrolled course plan
//                    // (1 slot for Normal, 2 for Fast track 8x2,
//                    //  4 for Fast track 4x4).
//                    .Where(x =>
//                        x.CommonSlots.Count(s => s.is_available) >=
//                        requiredSlotsPerWeek)
//                    .ToList();

//                // =====================================================
//                // STEP 7: GET FEEDBACK / RATINGS
//                // =====================================================

//                var tutorRatings = await db.Feedbacks
//                    .Where(f =>
//                        f.FeedbackBy == "Student" &&
//                        f.CourseId == courseId)
//                    .GroupBy(f => f.TutorId)
//                    .Select(g => new
//                    {
//                        TutorId = g.Key,
//                        AverageRating = g.Average(x => x.Rating),
//                        TotalReviews = g.Count()
//                    })
//                    .ToListAsync();

//                var ratingsLookup = tutorRatings.ToDictionary(r => r.TutorId);

//                // =====================================================
//                // STEP 8: BUILD RESULT & OPTIONAL TRAVEL ESTIMATE
//                // =====================================================

//                bool studentHasLocation = TravelTimeService.IsValidCoordinate(
//                    student.Latitude,
//                    student.Longitude);

//                var nonVisitingTravelEstimates = new Dictionary<int, TravelEstimateResult>();

//                if (studentHasLocation)
//                {
//                    var travelTargets = tutorsWithCommonSlots
//                        .Where(x => TravelTimeService.IsValidCoordinate(x.Tutor.Latitude, x.Tutor.Longitude))
//                        .Select(x => new TravelDestination(
//                            x.TutorId,
//                            x.Tutor.Latitude!.Value,
//                            x.Tutor.Longitude!.Value))
//                        .ToList();

//                    if (travelTargets.Count > 0)
//                    {
//                        nonVisitingTravelEstimates = await _travelTimeService.GetDrivingTravelEstimatesAsync(
//                            student.Latitude!.Value,
//                            student.Longitude!.Value,
//                            travelTargets,
//                            HttpContext?.RequestAborted ?? CancellationToken.None);
//                    }
//                }

//                var result = tutorsWithCommonSlots
//                    .Select(x =>
//                    {
//                        bool tutorHasLocation = TravelTimeService.IsValidCoordinate(
//                            x.Tutor.Latitude,
//                            x.Tutor.Longitude);

//                        double? distanceKm = null;
//                        int? travelTimeMinutes = null;
//                        string travelStatus;
//                        string? travelMessage;

//                        if (!tutorHasLocation)
//                        {
//                            travelStatus = "location_unavailable";
//                            travelMessage = "Tutor location is unavailable.";
//                        }
//                        else if (!studentHasLocation)
//                        {
//                            travelStatus = "location_unavailable";
//                            travelMessage = "Student location is unavailable.";
//                        }
//                        else if (nonVisitingTravelEstimates.TryGetValue(x.TutorId, out var estimate))
//                        {
//                            travelStatus = estimate.Status;
//                            travelMessage = estimate.Message;

//                            if (estimate.DistanceKm.HasValue || estimate.TravelTimeMinutes.HasValue)
//                            {
//                                distanceKm = estimate.DistanceKm;
//                                travelTimeMinutes = estimate.TravelTimeMinutes;
//                            }
//                        }
//                        else
//                        {
//                            travelStatus = "routing_error";
//                            travelMessage = "Unable to calculate road travel time right now.";
//                        }

//                        ratingsLookup.TryGetValue(
//                            x.TutorId,
//                            out var ratingInfo);

//                        double averageRating =
//                            ratingInfo != null
//                                ? Math.Round((double)ratingInfo.AverageRating, 1)
//                                : 0;

//                        int totalReviews =
//                            ratingInfo?.TotalReviews ?? 0;

//                        // PREVIOUS TEACHERS

//                        object tutorPreviousTeachers =
//                            previousTeachersLookup.TryGetValue(
//                                x.TutorId,
//                                out var teachers)
//                                ? teachers
//                                : new List<object>();

//                        // PROGRAMMING LANGUAGES

//                        object tutorProgrammingLanguages =
//                            programmingLanguagesLookup.TryGetValue(
//                                x.TutorId,
//                                out var languages)
//                                ? languages
//                                : new List<object>();

//                        return new
//                        {
//                            tutor_id = x.TutorId,

//                            tutor_name = x.User.FullName,

//                            location = x.Tutor.Location,
//                            latitude = tutorHasLocation ? x.Tutor.Latitude : (double?)null,
//                            longitude = tutorHasLocation ? x.Tutor.Longitude : (double?)null,
//                            is_location_available = tutorHasLocation,
//                            // No profile image field/path exists in the current SQL schema.
//                            profile_picture_url = (string?)null,
//                            subject = selectedCourseTitle,
//                            distance = distanceKm,
//                            distance_km = distanceKm,
//                            travel_time_minutes = travelTimeMinutes,
//                            travel_mode = "driving",
//                            travel_status = travelStatus,
//                            travel_message = travelMessage,

//                            qualification = x.Tutor.Qualification,

//                            experience = x.Tutor.Experience,

//                            teaching_mode = x.Tutor.TeachingMode,

//                            course_id = courseId,

//                            institute = x.Institute,

//                            grade = x.Grade,

//                            // NEW FIELDS

//                            lab_completed = x.LabCompleted,

//                            previous_teachers = tutorPreviousTeachers,

//                            programming_languages =
//                                tutorProgrammingLanguages,

//                            hourly_rate = x.HourlyRate,

//                            average_rating = averageRating,

//                            total_reviews = totalReviews,

//                            common_slots = x.CommonSlots
//                        };
//                    })
//                    .ToList();

//                // =====================================================
//                // STEP 9: SORT
//                // =====================================================

//                switch (sortBy)
//                {
//                    case "institute":

//                        result = result
//                            .OrderBy(x => x.institute ?? "")
//                            .ThenByDescending(x => x.average_rating)
//                            .ToList();

//                        break;

//                    case "feedback":

//                        result = result
//                            .OrderByDescending(x => x.average_rating)
//                            .ThenByDescending(x => x.total_reviews)
//                            .ToList();

//                        break;

//                    case "grade":

//                        result = result
//                            .OrderBy(x => GetGradeOrder(x.grade))
//                            .ThenByDescending(x => x.average_rating)
//                            .ToList();

//                        break;

//                    case "fee":

//                        result = result
//                            .OrderBy(x => x.hourly_rate)
//                            .ThenByDescending(x => x.average_rating)
//                            .ToList();

//                        break;

//                    default:

//                        result = result
//                            .OrderByDescending(x => x.average_rating)
//                            .ThenByDescending(x => x.total_reviews)
//                            .ToList();

//                        break;
//                }

//                // =====================================================
//                // STEP 10: NO RESULT
//                // =====================================================

//                if (result.Count == 0)
//                {
//                    return NotFound(new
//                    {
//                        message =
//                            "No approved Non-Visiting tutors are available for this course and selected schedule because no LT room has available capacity."
//                    });
//                }

//                // =====================================================
//                // STEP 11: FINAL RESPONSE
//                // =====================================================

//                return Ok(new
//                {
//                    sort_by = sortBy,

//                    course_id = courseId,

//                    teaching_mode = "Non-Visiting",

//                    plan_type = enrolledPlanType,

//                    required_slots_per_week = requiredSlotsPerWeek,

//                    total_tutors = result.Count,

//                    tutors = result
//                });
//            }
//            catch (Exception ex)
//            {
//                Console.WriteLine(
//                    "SEARCH NON-VISITING TUTOR ERROR: " + ex.ToString());

//                return StatusCode(500, new
//                {
//                    message =
//                        "An error occurred while searching Non-Visiting tutors.",

//                    error = ex.Message
//                });
//            }
//        }


//        [Authorize]
//        [HttpPost("create-request")]
//        public async Task<IActionResult> CreateRequest([FromBody] CreateRequestDto dto)
//        {
//            using var transaction =
//                await db.Database.BeginTransactionAsync();

//            try
//            {
//                // =========================================
//                // STEP 1: VALIDATE DTO
//                // =========================================

//                if (dto == null)
//                {
//                    return BadRequest(new
//                    {
//                        message = "Invalid request data."
//                    });
//                }

//                if (dto.course_id <= 0)
//                {
//                    return BadRequest(new
//                    {
//                        message = "Valid course is required."
//                    });
//                }

//                // =========================================
//                // STEP 2: VALIDATE TUTOR REQUESTS
//                // =========================================

//                if (dto.tutor_requests == null ||
//                    dto.tutor_requests.Count == 0)
//                {
//                    return BadRequest(new
//                    {
//                        message = "At least one tutor must be selected."
//                    });
//                }

//                // Each tutor must appear only once
//                var duplicateTutorIds = dto.tutor_requests
//                    .GroupBy(x => x.tutor_id)
//                    .Where(g => g.Count() > 1)
//                    .Select(g => g.Key)
//                    .ToList();

//                if (duplicateTutorIds.Any())
//                {
//                    return BadRequest(new
//                    {
//                        message = "Duplicate tutors are not allowed.",
//                        duplicate_tutor_ids = duplicateTutorIds
//                    });
//                }

//                // =========================================
//                // STEP 3: VALIDATE INDIVIDUAL TUTOR SLOTS
//                //
//                // Each tutor now carries ALL the weekly slots the
//                // student selected for them (exactly 1, 2 or 4
//                // slots depending on the enrolled course plan).
//                // The old single day/time fields are still
//                // accepted as a fallback for one-slot plans.
//                // =========================================

//                var normalizedSlotsByTutor =
//                    new Dictionary<int, List<(string Day, string Time)>>();

//                foreach (var tutorSlot in dto.tutor_requests)
//                {
//                    if (tutorSlot.tutor_id <= 0)
//                    {
//                        return BadRequest(new
//                        {
//                            message = "Invalid tutor ID."
//                        });
//                    }

//                    // Build the raw slot list for this tutor.

//                    var rawSlots = new List<(string? Day, string? Time)>();

//                    if (tutorSlot.slots != null &&
//                        tutorSlot.slots.Count > 0)
//                    {
//                        foreach (var slot in tutorSlot.slots)
//                        {
//                            rawSlots.Add((slot?.day, slot?.time));
//                        }
//                    }
//                    else
//                    {
//                        // Backward compatibility: old clients
//                        // send a single day/time pair.

//                        rawSlots.Add((tutorSlot.day, tutorSlot.time));
//                    }

//                    var tutorSlots =
//                        new List<(string Day, string Time)>();

//                    foreach (var rawSlot in rawSlots)
//                    {
//                        if (string.IsNullOrWhiteSpace(rawSlot.Day))
//                        {
//                            return BadRequest(new
//                            {
//                                message = $"Day is missing for Tutor ID {tutorSlot.tutor_id}."
//                            });
//                        }

//                        // =====================================
//                        // NORMALIZE DAY USING EXISTING HELPER
//                        // DO NOT MODIFY NormalizeDay()
//                        // =====================================

//                        string normalizedDay =
//                            NormalizeDay(rawSlot.Day);

//                        // Convert normalized day into DayOfWeek
//                        if (!Enum.TryParse<DayOfWeek>(
//                                normalizedDay,
//                                true,
//                                out DayOfWeek selectedDay))
//                        {
//                            return BadRequest(new
//                            {
//                                message = $"Invalid day for Tutor ID {tutorSlot.tutor_id}.",
//                                received_day = rawSlot.Day,
//                                normalized_day = normalizedDay,
//                                allowed_days = new[]
//                                {
//                                    "Monday",
//                                    "Tuesday",
//                                    "Wednesday",
//                                    "Thursday",
//                                    "Friday",
//                                    "Saturday",
//                                    "Sunday"
//                                }
//                            });
//                        }

//                        if (string.IsNullOrWhiteSpace(rawSlot.Time))
//                        {
//                            return BadRequest(new
//                            {
//                                message = $"Time is missing for Tutor ID {tutorSlot.tutor_id}."
//                            });
//                        }

//                        // =====================================
//                        // STORE STANDARD DAY FORMAT
//                        // =====================================

//                        // Sat  -> Saturday
//                        // Mon  -> Monday
//                        // Tue  -> Tuesday
//                        // Wed  -> Wednesday
//                        // Thu  -> Thursday
//                        // Fri  -> Friday
//                        // Sun  -> Sunday

//                        // =====================================
//                        // NORMALIZE TIME
//                        // =====================================

//                        // Keep original display format but remove
//                        // unnecessary leading/trailing spaces.

//                        string slotTime = rawSlot.Time.Trim();

//                        // The time must be a parseable range
//                        // because it is stored as start/end in
//                        // the Request_Slot table.

//                        if (!TryParseTimeRange(
//                                slotTime,
//                                out TimeSpan slotStartTime,
//                                out TimeSpan slotEndTime))
//                        {
//                            return BadRequest(new
//                            {
//                                message =
//                                    "Invalid time format. Use a range like 4:00-5:00 pm.",

//                                tutor_id = tutorSlot.tutor_id,

//                                time = slotTime
//                            });
//                        }

//                        tutorSlots.Add(
//                            (selectedDay.ToString(), slotTime));
//                    }

//                    // =========================================
//                    // DUPLICATE SLOT CHECK WITHIN THE TUTOR
//                    // =========================================

//                    bool hasDuplicateSlot = tutorSlots
//                        .GroupBy(s =>
//                            NormalizeDay(s.Day) + "|" +
//                            NormalizeTime(s.Time))
//                        .Any(g => g.Count() > 1);

//                    if (hasDuplicateSlot)
//                    {
//                        return BadRequest(new
//                        {
//                            message =
//                                "Duplicate slots are not allowed " +
//                                $"for Tutor ID {tutorSlot.tutor_id}."
//                        });
//                    }

//                    normalizedSlotsByTutor[tutorSlot.tutor_id] =
//                        tutorSlots;
//                }

//                // =========================================
//                // STEP 4: VALIDATE LEARNING MODE
//                // =========================================

//                if (string.IsNullOrWhiteSpace(dto.learning_mode))
//                {
//                    return BadRequest(new
//                    {
//                        message = "Learning mode is required."
//                    });
//                }

//                string learningMode = dto.learning_mode.Trim();

//                if (!string.Equals(
//                        learningMode,
//                        "FullTime",
//                        StringComparison.OrdinalIgnoreCase) &&
//                    !string.Equals(
//                        learningMode,
//                        "SpecificTime",
//                        StringComparison.OrdinalIgnoreCase))
//                {
//                    return BadRequest(new
//                    {
//                        message = "Invalid learning mode. Use FullTime or SpecificTime."
//                    });
//                }

//                if (string.Equals(
//                        learningMode,
//                        "SpecificTime",
//                        StringComparison.OrdinalIgnoreCase))
//                {
//                    if (!dto.learning_duration.HasValue ||
//                        dto.learning_duration.Value <= 0 ||
//                        string.IsNullOrWhiteSpace(dto.learning_duration_unit))
//                    {
//                        return BadRequest(new
//                        {
//                            message = "Learning duration and unit are required."
//                        });
//                    }

//                    string durationUnit =
//                        dto.learning_duration_unit.Trim();

//                    if (!new[] { "Days", "Weeks", "Months" }
//                        .Contains(durationUnit, StringComparer.OrdinalIgnoreCase))
//                    {
//                        return BadRequest(new
//                        {
//                            message = "Invalid learning duration unit. Use Days, Weeks or Months."
//                        });
//                    }

//                    dto.learning_duration_unit =
//                        char.ToUpper(durationUnit[0]) +
//                        durationUnit.Substring(1).ToLower();
//                }

//                // =========================================
//                // STEP 5: GET LOGGED-IN STUDENT
//                // =========================================

//                var userIdClaim =
//                    User.FindFirst(ClaimTypes.NameIdentifier)?.Value;

//                if (!int.TryParse(userIdClaim, out int userId))
//                {
//                    return Unauthorized(new
//                    {
//                        message = "Invalid user ID."
//                    });
//                }

//                var student = await db.Students
//                    .FirstOrDefaultAsync(s => s.UserId == userId);

//                if (student == null)
//                {
//                    return NotFound(new
//                    {
//                        message = "Student not found."
//                    });
//                }

//                // =========================================
//                // STEP 6: GET COURSE
//                // =========================================

//                var course = await db.Courses
//                    .FirstOrDefaultAsync(c =>
//                        c.CourseId == dto.course_id);

//                if (course == null)
//                {
//                    return NotFound(new
//                    {
//                        message = "Course not found."
//                    });
//                }

//                // Use the plan saved at enrollment; never trust plan fields sent by a client.
//                var enrollment = await db.StudentCourses.AsNoTracking()
//                    .FirstOrDefaultAsync(sc => sc.StudentId == student.StudentId && sc.CourseId == dto.course_id);
//                if (enrollment == null)
//                    return BadRequest(new { message = "Enroll in this course before requesting a tutor." });

//                var planType = enrollment.SelectedPlanType;
//                var requestedWeeks = enrollment.SelectedDurationWeeks ?? 0;
//                var requestedClassesPerWeek = enrollment.SelectedClassesPerWeek ?? 0;
//                bool validPlan = (planType == "Normal" && requestedWeeks == 16 && requestedClassesPerWeek == 1)
//                    || (planType == "Accelerated" && requestedWeeks == 8 && requestedClassesPerWeek == 2)
//                    || (planType == "Accelerated" && requestedWeeks == 4 && requestedClassesPerWeek == 4);
//                if (!validPlan || enrollment.SelectedTotalClasses != 16)
//                    return BadRequest(new { message = "This enrollment has no valid course plan. Contact an administrator." });

//                const int originalWeeks = 16;
//                const int originalClassesPerWeek = 1;
//                const int originalTotalClasses = 16;

//                // =========================================
//                // STEP 6.5: ENFORCE EXACT SLOT COUNT PER TUTOR
//                //
//                //   Plan 1   (Normal)      -> exactly 1 slot/week
//                //   Plan 2.1 (Accelerated) -> exactly 2 slots/week
//                //   Plan 2.2 (Accelerated) -> exactly 4 slots/week
//                // =========================================

//                int requiredSlotsPerWeek = requestedClassesPerWeek;

//                foreach (var tutorSlot in dto.tutor_requests)
//                {
//                    var tutorSlotList =
//                        normalizedSlotsByTutor[tutorSlot.tutor_id];

//                    if (tutorSlotList.Count != requiredSlotsPerWeek)
//                    {
//                        return BadRequest(new
//                        {
//                            message =
//                                $"Your plan requires exactly {requiredSlotsPerWeek} slot(s) per week. " +
//                                $"You selected {tutorSlotList.Count} slot(s) for Tutor ID {tutorSlot.tutor_id}.",

//                            tutor_id = tutorSlot.tutor_id,

//                            required_slots_per_week =
//                                requiredSlotsPerWeek,

//                            selected_slots = tutorSlotList.Count
//                        });
//                    }
//                }

//                // =========================================
//                // STEP 10: VALIDATE START DATE
//                // =========================================

//                DateOnly startDate =
//                    dto.start_date ??
//                    DateOnly.FromDateTime(DateTime.Today);

//                DateOnly today =
//                    DateOnly.FromDateTime(DateTime.Today);

//                if (startDate < today)
//                {
//                    return BadRequest(new
//                    {
//                        message = "Start date cannot be in the past."
//                    });
//                }

//                // =========================================
//                // STEP 11: VALIDATE ALL SELECTED TUTORS
//                // =========================================

//                var selectedTutorIds = dto.tutor_requests
//                    .Select(x => x.tutor_id)
//                    .ToList();

//                var tutors = await db.Tutors
//                    .Where(t => selectedTutorIds.Contains(t.TutorId))
//                    .ToListAsync();

//                var missingTutorIds = selectedTutorIds
//                    .Except(tutors.Select(t => t.TutorId))
//                    .ToList();

//                if (missingTutorIds.Any())
//                {
//                    return NotFound(new
//                    {
//                        message = "One or more tutors were not found.",
//                        missing_tutor_ids = missingTutorIds
//                    });
//                }

//                // =========================================
//                // STEP 11.5: VALIDATE SLOTS ARE COMMON AND FREE
//                //
//                // Every selected slot must be common to BOTH the
//                // student's schedule and the tutor's schedule,
//                // and must not collide with any accepted class
//                // of that tutor.
//                // =========================================

//                var studentScheduleRows = await db.StudentSchedules
//                    .Where(s => s.StudentId == student.StudentId)
//                    .ToListAsync();

//                var tutorScheduleRows = await db.Schedules
//                    .Where(s =>
//                        s.TutorId != null &&
//                        selectedTutorIds.Contains(s.TutorId.Value))
//                    .ToListAsync();

//                var acceptedClassRequests = await db.Requests
//                    .Where(r =>
//                        r.Status == "Accepted" &&
//                        r.TutorId != null &&
//                        selectedTutorIds.Contains(r.TutorId.Value))
//                    .ToListAsync();

//                foreach (var tutorSlot in dto.tutor_requests)
//                {
//                    var tutorScheduleRowsForTutor =
//                        tutorScheduleRows
//                            .Where(s =>
//                                s.TutorId == tutorSlot.tutor_id)
//                            .ToList();

//                    foreach (var slot in
//                        normalizedSlotsByTutor[tutorSlot.tutor_id])
//                    {
//                        // -------------------------------------
//                        // SLOT MUST BE IN THE STUDENT SCHEDULE
//                        // -------------------------------------

//                        bool commonWithStudent =
//                            studentScheduleRows.Any(s =>
//                                NormalizeDay(s.Day) ==
//                                    NormalizeDay(slot.Day) &&
//                                NormalizeTime(s.Time) ==
//                                    NormalizeTime(slot.Time));

//                        if (!commonWithStudent)
//                        {
//                            return BadRequest(new
//                            {
//                                message =
//                                    "Slot is not in your own schedule " +
//                                    $"(Tutor ID {tutorSlot.tutor_id}): " +
//                                    $"{slot.Day} {slot.Time}."
//                            });
//                        }

//                        // -----------------------------------
//                        // SLOT MUST BE IN THE TUTOR SCHEDULE
//                        // -----------------------------------

//                        bool commonWithTutor =
//                            tutorScheduleRowsForTutor.Any(s =>
//                                NormalizeDay(s.Day) ==
//                                    NormalizeDay(slot.Day) &&
//                                NormalizeTime(s.Time) ==
//                                    NormalizeTime(slot.Time));

//                        if (!commonWithTutor)
//                        {
//                            return BadRequest(new
//                            {
//                                message =
//                                    "Slot is not in the tutor's schedule " +
//                                    $"(Tutor ID {tutorSlot.tutor_id}): " +
//                                    $"{slot.Day} {slot.Time}."
//                            });
//                        }

//                        // -------------------------------------
//                        // SLOT MUST NOT HIT AN ACCEPTED CLASS
//                        // -------------------------------------

//                        bool blockedByAcceptedClass =
//                            acceptedClassRequests.Any(r =>
//                                r.TutorId == tutorSlot.tutor_id &&
//                                NormalizeDay(r.Day) ==
//                                    NormalizeDay(slot.Day) &&
//                                (
//                                    (
//                                        TryParseTimeRange(
//                                            r.Time,
//                                            out TimeSpan bookedStart,
//                                            out TimeSpan bookedEnd) &&
//                                        TryParseTimeRange(
//                                            slot.Time,
//                                            out TimeSpan slotStart,
//                                            out TimeSpan slotEnd) &&
//                                        slotStart < bookedEnd &&
//                                        bookedStart < slotEnd
//                                    )
//                                    ||
//                                    (
//                                        !TryParseTimeRange(
//                                            r.Time,
//                                            out _,
//                                            out _) &&
//                                        NormalizeTime(r.Time) ==
//                                            NormalizeTime(slot.Time)
//                                    )
//                                ));

//                        if (blockedByAcceptedClass)
//                        {
//                            return BadRequest(new
//                            {
//                                message =
//                                    "Slot overlaps an accepted class of this tutor " +
//                                    $"(Tutor ID {tutorSlot.tutor_id}): " +
//                                    $"{slot.Day} {slot.Time}."
//                            });
//                        }
//                    }
//                }

//                // =========================================
//                // STEP 12: CHECK EXISTING SEARCHING GROUP
//                // =========================================

//                var existingGroup = await db.RequestGroups
//                    .FirstOrDefaultAsync(g =>
//                        g.StudentId == student.StudentId &&
//                        g.CourseId == dto.course_id &&
//                        g.Status == "Searching");

//                if (existingGroup != null)
//                {
//                    return BadRequest(new
//                    {
//                        message = "You already have an active tutor request.",
//                        request_group_id = existingGroup.RequestGroupId
//                    });
//                }

//                // =========================================
//                // STEP 13: CREATE REQUEST GROUP
//                // =========================================

//                var group = new RequestGroup
//                {
//                    StudentId = student.StudentId,

//                    CourseId = dto.course_id,

//                    CreatedDate = DateTime.Now,

//                    Status = "Searching",

//                    CurrentRequestId = null
//                };

//                db.RequestGroups.Add(group);

//                await db.SaveChangesAsync();

//                // =========================================
//                // STEP 14: CREATE COURSE PLAN
//                // =========================================

//                var plan = new RequestCoursePlan
//                {
//                    RequestGroupId = group.RequestGroupId,

//                    OriginalDurationWeeks = originalWeeks,

//                    OriginalClassesPerWeek =
//                        originalClassesPerWeek,

//                    RequestedDurationWeeks = requestedWeeks,

//                    RequestedClassesPerWeek =
//                        requestedClassesPerWeek,

//                    TotalClasses = originalTotalClasses,

//                    PlanType = planType,

//                    StartDate = startDate,

//                    TargetEndDate = null,

//                    Status = "Pending",

//                    CreatedDate = DateTime.Now
//                };

//                db.RequestCoursePlans.Add(plan);

//                await db.SaveChangesAsync();

//                // =========================================
//                // STEP 15: CREATE INDIVIDUAL TUTOR REQUESTS
//                // =========================================

//                DateTime now = DateTime.Now;

//                var requests = new List<Request>();

//                for (int i = 0; i < dto.tutor_requests.Count; i++)
//                {
//                    var tutorSlot = dto.tutor_requests[i];

//                    bool isFirstTutor = i == 0;

//                    // =====================================
//                    // FIND FIRST CLASS DATE FOR THIS TUTOR
//                    // =====================================

//                    // Each tutor can have different weekly slots.
//                    // The first selected slot is the primary slot
//                    // and is kept on Request.Day/Time for backward
//                    // compatibility with existing screens.

//                    var tutorSelectedSlots =
//                        normalizedSlotsByTutor[tutorSlot.tutor_id];

//                    DayOfWeek selectedDay =
//                        Enum.Parse<DayOfWeek>(
//                            tutorSelectedSlots[0].Day,
//                            true);

//                    int daysToAdd =
//                        ((int)selectedDay -
//                         (int)startDate.DayOfWeek + 7) % 7;

//                    DateOnly tutorClassDate =
//                        startDate.AddDays(daysToAdd);

//                    // =====================================
//                    // CREATE REQUEST
//                    // =====================================

//                    var tutorRequest = new Request
//                    {
//                        StudentId = student.StudentId,

//                        TutorId = tutorSlot.tutor_id,

//                        CourseId = dto.course_id,

//                        // IMPORTANT:
//                        // Each tutor gets their own time.
//                        // Primary slot = first selected slot.
//                        Time = tutorSelectedSlots[0].Time,

//                        RequestDate = now,

//                        Status = isFirstTutor
//                            ? "Pending"
//                            : "Queued",

//                        // Individual tutor class date
//                        ClassDate = tutorClassDate,

//                        // Individual tutor day
//                        // (primary slot = first selected slot)
//                        Day = tutorSelectedSlots[0].Day,

//                        RequestType = "Normal",

//                        ParentRequestId = null,

//                        LearningMode = learningMode,

//                        LearningDuration =
//                            string.Equals(
//                                learningMode,
//                                "SpecificTime",
//                                StringComparison.OrdinalIgnoreCase)
//                                ? dto.learning_duration
//                                : null,

//                        LearningDurationUnit =
//                            string.Equals(
//                                learningMode,
//                                "SpecificTime",
//                                StringComparison.OrdinalIgnoreCase)
//                                ? dto.learning_duration_unit
//                                : null,

//                        RequestGroupId = group.RequestGroupId,

//                        TutorSequence = i + 1,

//                        // Only first tutor receives request immediately
//                        ResponseDeadline = isFirstTutor
//                            ? now.AddMinutes(2)
//                            : null
//                    };

//                    requests.Add(tutorRequest);
//                }

//                db.Requests.AddRange(requests);

//                await db.SaveChangesAsync();

//                // =========================================
//                // STEP 15.1: STORE ALL SELECTED WEEKLY SLOTS
//                //
//                // Request_Slot keeps every weekly slot the
//                // student selected for the tutor (1, 2 or 4
//                // slots according to the enrolled plan).
//                // The tutor acceptance flow uses these slots
//                // as the final weekly class schedule.
//                // =========================================

//                var requestSlotRows = new List<RequestSlot>();

//                foreach (var tutorRequest in requests)
//                {
//                    foreach (var slot in
//                        normalizedSlotsByTutor[
//                            tutorRequest.TutorId!.Value])
//                    {
//                        TryParseTimeRange(
//                            slot.Time,
//                            out TimeSpan slotStartTime,
//                            out TimeSpan slotEndTime);

//                        requestSlotRows.Add(new RequestSlot
//                        {
//                            RequestId = tutorRequest.RequestId,

//                            Day = slot.Day,

//                            StartTime =
//                                TimeOnly.FromTimeSpan(slotStartTime),

//                            EndTime =
//                                TimeOnly.FromTimeSpan(slotEndTime),

//                            CreatedDate = DateTime.Now
//                        });
//                    }
//                }

//                db.RequestSlots.AddRange(requestSlotRows);

//                await db.SaveChangesAsync();

//                // =========================================
//                // STEP 16: SET CURRENT REQUEST
//                // =========================================

//                group.CurrentRequestId =
//                    requests[0].RequestId;

//                await db.SaveChangesAsync();

//                // =========================================
//                // STEP 17: COMMIT TRANSACTION
//                // =========================================

//                await transaction.CommitAsync();

//                foreach (var dispatched in requests.Where(r => r.Status == "Pending"))
//                    await _notificationService.TryNotifyNewTutorRequestAsync(dispatched.RequestId);

//                // =========================================
//                // STEP 18: RESPONSE
//                // =========================================

//                return Ok(new
//                {
//                    success = true,

//                    message = "Tutor requests created successfully. Each tutor has their own selected day and time.",

//                    request_group_id = group.RequestGroupId,

//                    request_id = requests[0].RequestId,

//                    plan_id = plan.PlanId,

//                    current_tutor_id = requests[0].TutorId,

//                    current_tutor_sequence =
//                        requests[0].TutorSequence,

//                    total_tutors = requests.Count,

//                    response_deadline =
//                        requests[0].ResponseDeadline,

//                    status = requests[0].Status,

//                    plan_type = planType,

//                    required_slots_per_week =
//                        requiredSlotsPerWeek,

//                    original_duration_weeks = originalWeeks,

//                    original_classes_per_week =
//                        originalClassesPerWeek,

//                    requested_duration_weeks = requestedWeeks,

//                    requested_classes_per_week =
//                        requestedClassesPerWeek,

//                    total_classes = originalTotalClasses,

//                    start_date = startDate,

//                    // Return each tutor's individual selection
//                    tutor_requests = requests.Select(r => new
//                    {
//                        request_id = r.RequestId,

//                        tutor_id = r.TutorId,

//                        tutor_sequence = r.TutorSequence,

//                        // Primary slot (first selected slot)
//                        day = r.Day,

//                        time = r.Time,

//                        class_date = r.ClassDate,

//                        status = r.Status,

//                        response_deadline = r.ResponseDeadline,

//                        // ALL weekly slots selected by the
//                        // student for this tutor
//                        slots = normalizedSlotsByTutor[
//                                r.TutorId!.Value]
//                            .Select(s => new
//                            {
//                                day = s.Day,

//                                time = s.Time
//                            })
//                            .ToList()
//                    }).ToList()
//                });
//            }
//            catch (Exception ex)
//            {
//                await transaction.RollbackAsync();

//                return StatusCode(500, new
//                {
//                    message = "Error while creating tutor requests.",

//                    error = ex.InnerException?.Message ?? ex.Message
//                });
//            }
//        }


//        [Authorize]
//        [HttpGet("all-classes")]
//        public async Task<IActionResult> GetAllClasses()
//        {
//            try
//            {
//                // Get Logged In User ID
//                var userIdClaim = User.FindFirst(ClaimTypes.NameIdentifier);

//                if (userIdClaim == null)
//                {
//                    return Unauthorized(new
//                    {
//                        success = false,
//                        message = "Invalid token"
//                    });
//                }

//                int userId = Convert.ToInt32(userIdClaim.Value);
//                // Find Student
//                var student = await db.Students
//                    .FirstOrDefaultAsync(s => s.UserId == userId);

//                if (student == null)
//                {
//                    return NotFound(new
//                    {
//                        success = false,
//                        message = "Student not found"
//                    });
//                }
//                // Fetch Student Classes
//                var classes = await (
//                    from r in db.Requests
//                    join t in db.Tutors
//                        on r.TutorId equals t.TutorId
//                    join tu in db.Users
//                        on t.UserId equals tu.UserId
//                    join c in db.Courses
//                        on r.CourseId equals c.CourseId
//                    where r.StudentId == student.StudentId
//                          && r.Status == "Accepted"
//                    orderby r.ClassDate descending
//                    select new
//                    {
//                        request_id = r.RequestId,
//                        tutor_id = t.TutorId,
//                        tutor_name = tu.FullName,
//                        course_id = c.CourseId,
//                        request_group_id = r.RequestGroupId,
//                        course_name = c.CourseTitle,
//                        class_date = r.ClassDate,
//                        day = r.Day,
//                        time = r.Time,
//                        request_type = r.RequestType,
//                        status = r.Status,
//                        request_date = r.RequestDate
//                    }

//                ).ToListAsync();

//                return Ok(new
//                {
//                    success = true,
//                    message = "Student classes fetched successfully",
//                    data = classes
//                });
//            }
//            catch (Exception ex)
//            {
//                return StatusCode(500, new
//                {
//                    success = false,
//                    message = ex.Message
//                });
//            }
//        }

//        /// <summary>
//        /// Ends one active student/tutor course relationship. Billing and all
//        /// release changes are performed atomically by CourseLeaveService.
//        /// </summary>
//        [Authorize(Roles = "Student")]
//        [HttpPost("leave-course")]
//        public async Task<IActionResult> LeaveCourse(
//            [FromBody] LeaveCourseRequest? request,
//            CancellationToken cancellationToken)
//        {
//            if (request is null || request.RequestGroupId <= 0)
//                return BadRequest(new { success = false, message = "request_group_id is required." });

//            var userIdValue = User.FindFirst(ClaimTypes.NameIdentifier)?.Value;
//            if (!int.TryParse(userIdValue, out var userId))
//                return Unauthorized(new { success = false, message = "Invalid user token." });

//            try
//            {
//                var result = await _courseLeaveService.LeaveAsync(
//                    request.RequestGroupId,
//                    userId,
//                    "Student",
//                    cancellationToken);

//                return Ok(new
//                {
//                    success = result.Success,
//                    already_processed = result.AlreadyProcessed,
//                    message = result.Message,
//                    request_group_id = result.RequestGroupId,
//                    student_id = result.StudentId,
//                    tutor_id = result.TutorId,
//                    course_id = result.CourseId,
//                    completed_classes = result.CompletedClasses,
//                    completed_hours = result.CompletedHours,
//                    hourly_rate = result.HourlyRate,
//                    payable_amount = result.PayableAmount,
//                    cancelled_future_classes = result.CancelledFutureClasses
//                });
//            }
//            catch (CourseLeaveException ex)
//            {
//                return StatusCode(ex.StatusCode, new { success = false, message = ex.Message });
//            }
//            catch (Exception)
//            {
//                return StatusCode(500, new
//                {
//                    success = false,
//                    message = "Unable to leave the course. No changes were committed."
//                });
//            }
//        }

//        //Today Classes
//        [Authorize]
//        [HttpGet("today-classes")]
//        public async Task<IActionResult> GetTodayClasses()
//        {
//            try
//            {
//                var userIdClaim = User.FindFirst(ClaimTypes.NameIdentifier);

//                if (userIdClaim == null)
//                {
//                    return Unauthorized(new
//                    {
//                        success = false,
//                        message = "Invalid token"
//                    });
//                }

//                int userId = Convert.ToInt32(userIdClaim.Value);

//                var student = await db.Students
//                    .FirstOrDefaultAsync(s => s.UserId == userId);

//                if (student == null)
//                {
//                    return NotFound(new
//                    {
//                        success = false,
//                        message = "Student not found"
//                    });
//                }

//                var today = DateOnly.FromDateTime(DateTime.Today);

//                var classes = await (
//                    from r in db.Requests
//                    join t in db.Tutors
//                        on r.TutorId equals t.TutorId
//                    join tu in db.Users
//                        on t.UserId equals tu.UserId
//                    join c in db.Courses
//                        on r.CourseId equals c.CourseId
//                    where r.StudentId == student.StudentId
//                          && r.Status == "Accepted"
//                          && r.ClassDate == today
//                    orderby r.Time
//                    select new
//                    {
//                        request_id = r.RequestId,
//                        tutor_id = t.TutorId,
//                        tutor_name = tu.FullName,
//                        course_id = c.CourseId,
//                        course_name = c.CourseTitle,
//                        class_date = r.ClassDate,
//                        day = r.Day,
//                        time = r.Time,
//                        request_type = r.RequestType,
//                        status = r.Status,
//                        request_date = r.RequestDate
//                    }
//                ).ToListAsync();

//                return Ok(new
//                {
//                    success = true,
//                    message = "Today's classes fetched successfully",
//                    data = classes
//                });
//            }
//            catch (Exception ex)
//            {
//                return StatusCode(500, new
//                {
//                    success = false,
//                    message = ex.Message
//                });
//            }
//        }

//        // ============================================================
//        // 1. GET ALL AVAILABLE SLOTS FOR RE-SCHEDULE / PRE-SCHEDULE
//        // ============================================================

//        [HttpGet("available-slots/{requestId}/{requestType}")]
//        public async Task<IActionResult> GetAvailableRescheduleSlots(int requestId, string requestType)
//        {
//            try
//            {
//                // ==========================================
//                // STEP 1: GET ORIGINAL REQUEST
//                // ==========================================

//                var request = await db.Requests
//                    .AsNoTracking()
//                    .FirstOrDefaultAsync(x => x.RequestId == requestId);

//                if (request == null)
//                {
//                    return NotFound(new
//                    {
//                        message = "Original class not found."
//                    });
//                }

//                if (!request.ClassDate.HasValue)
//                {
//                    return BadRequest(new
//                    {
//                        message = "Original class date is missing."
//                    });
//                }

//                // ==========================================
//                // STEP 2: VALIDATE REQUEST TYPE
//                // ==========================================

//                if (string.IsNullOrWhiteSpace(requestType))
//                {
//                    return BadRequest(new
//                    {
//                        message = "Request type is required."
//                    });
//                }

//                requestType = requestType.Trim();

//                bool isReschedule = requestType.Equals(
//                    "Reschedule",
//                    StringComparison.OrdinalIgnoreCase);

//                bool isPreschedule = requestType.Equals(
//                    "Preschedule",
//                    StringComparison.OrdinalIgnoreCase);

//                if (!isReschedule && !isPreschedule)
//                {
//                    return BadRequest(new
//                    {
//                        message = "Request type must be Reschedule or Preschedule."
//                    });
//                }

//                // ==========================================
//                // STEP 3: GET ORIGINAL DATE AND DAY
//                // ==========================================

//                DateOnly originalDate = request.ClassDate.Value;

//                DateOnly today = DateOnly.FromDateTime(DateTime.Today);

//                string originalDay = NormalizeDay(
//                    originalDate.DayOfWeek.ToString());

//                // ==========================================
//                // STEP 4: GET TUTOR SCHEDULES
//                // ==========================================

//                var tutorSchedules = await db.Schedules
//                    .AsNoTracking()
//                    .Where(x => x.TutorId == request.TutorId)
//                    .ToListAsync();

//                // ==========================================
//                // STEP 5: GET STUDENT SCHEDULES
//                // ==========================================

//                var studentSchedules = await db.StudentSchedules
//                    .AsNoTracking()
//                    .Where(x => x.StudentId == request.StudentId)
//                    .ToListAsync();

//                if (!tutorSchedules.Any() || !studentSchedules.Any())
//                {
//                    return Ok(new
//                    {
//                        requestId,
//                        requestType,
//                        originalClassDate = originalDate,
//                        originalDay,
//                        totalAvailableSlots = 0,
//                        availableSlots = new List<AvailableSlotDto>()
//                    });
//                }

//                // ==========================================
//                // STEP 6: GET ACCEPTED CLASSES
//                // EXCLUDE ORIGINAL REQUEST
//                // ==========================================

//                var bookedRequests = await db.Requests
//                    .AsNoTracking()
//                    .Where(x =>
//                        x.Status == "Accepted" &&
//                        x.RequestId != request.RequestId &&
//                        (
//                            x.TutorId == request.TutorId ||
//                            x.StudentId == request.StudentId
//                        ))
//                    .ToListAsync();

//                // ==========================================
//                // STEP 7: FIND COMMON WEEKDAY AND TIME SLOTS
//                // ==========================================

//                var matchingSlots = new List<(string Day, string Time)>();

//                foreach (var tutorSlot in tutorSchedules)
//                {
//                    string tutorDay = NormalizeDay(tutorSlot.Day);

//                    // Only original class weekday
//                    if (tutorDay != originalDay)
//                        continue;

//                    string tutorTime = NormalizeTime(tutorSlot.Time);

//                    // Check student has same weekday and time
//                    bool studentHasSameSlot = studentSchedules.Any(s =>
//                        NormalizeDay(s.Day) == originalDay &&
//                        NormalizeTime(s.Time) == tutorTime
//                    );

//                    if (!studentHasSameSlot)
//                        continue;

//                    // Prevent duplicate slots
//                    bool alreadyAdded = matchingSlots.Any(s =>
//                        NormalizeTime(s.Time) == tutorTime
//                    );

//                    if (alreadyAdded)
//                        continue;

//                    matchingSlots.Add((
//                        originalDay,
//                        tutorSlot.Time
//                    ));
//                }

//                if (!matchingSlots.Any())
//                {
//                    return Ok(new
//                    {
//                        requestId,
//                        requestType,
//                        originalClassDate = originalDate,
//                        originalDay,
//                        totalAvailableSlots = 0,
//                        availableSlots = new List<AvailableSlotDto>()
//                    });
//                }

//                // ==========================================
//                // STEP 8: GENERATE CANDIDATE DATES
//                // AND CHECK AVAILABLE SLOTS
//                // ==========================================
//                // Scan a wide window (120 days) instead of only a few
//                // occurrences, so free dates beyond a fully-booked
//                // weekly series are still found.

//                List<AvailableSlotDto> availableSlots = new();

//                DateOnly scanStart;
//                DateOnly scanEnd;

//                if (isReschedule)
//                {
//                    // RE-SCHEDULE:
//                    // Scan forward from the original date (or today)
//                    // up to 120 days ahead.

//                    DateOnly anchorDate =
//                        originalDate > today ? originalDate : today;

//                    scanStart = anchorDate.AddDays(1);

//                    scanEnd = today.AddDays(120);
//                }
//                else
//                {
//                    // PRE-SCHEDULE:
//                    // Scan backward from the day before the original
//                    // date, but never before today.

//                    scanStart = today;

//                    scanEnd = originalDate.AddDays(-1);
//                }

//                for (
//                    DateOnly currentDate = scanStart;
//                    currentDate <= scanEnd && availableSlots.Count < 8;
//                    currentDate = currentDate.AddDays(1))
//                {
//                    // Only the original class weekday is allowed.
//                    if (
//                        NormalizeDay(currentDate.DayOfWeek.ToString())
//                        != originalDay)
//                    {
//                        continue;
//                    }

//                    foreach (var slot in matchingSlots)
//                    {
//                        if (availableSlots.Count >= 8)
//                            break;

//                        string selectedTime = NormalizeTime(slot.Time);

//                        // ----------------------------------
//                        // CHECK TUTOR AVAILABILITY
//                        // ----------------------------------

//                        bool tutorAvailable = tutorSchedules.Any(t =>
//                            NormalizeDay(t.Day) == originalDay &&
//                            NormalizeTime(t.Time) == selectedTime
//                        );

//                        if (!tutorAvailable)
//                            continue;

//                        // ----------------------------------
//                        // CHECK STUDENT AVAILABILITY
//                        // ----------------------------------

//                        bool studentAvailable = studentSchedules.Any(s =>
//                            NormalizeDay(s.Day) == originalDay &&
//                            NormalizeTime(s.Time) == selectedTime
//                        );

//                        if (!studentAvailable)
//                            continue;

//                        // ----------------------------------
//                        // CHECK ACCEPTED CLASS CONFLICTS
//                        // ----------------------------------

//                        bool isBooked = bookedRequests.Any(x =>
//                            x.ClassDate == currentDate &&
//                            NormalizeTime(x.Time) == selectedTime
//                        );

//                        if (isBooked)
//                            continue;

//                        // ----------------------------------
//                        // PREVENT DUPLICATES
//                        // ----------------------------------

//                        bool alreadyAdded = availableSlots.Any(x =>
//                            DateOnly.FromDateTime(x.ClassDate) ==
//                                currentDate &&
//                            NormalizeTime(x.Time) == selectedTime
//                        );

//                        if (alreadyAdded)
//                            continue;

//                        // ----------------------------------
//                        // ADD AVAILABLE SLOT
//                        // ----------------------------------

//                        availableSlots.Add(new AvailableSlotDto
//                        {
//                            Day = currentDate.DayOfWeek.ToString(),

//                            Time = slot.Time,

//                            ClassDate =
//                                currentDate.ToDateTime(TimeOnly.MinValue)
//                        });
//                    }
//                }

//                // ==========================================
//                // STEP 10: SORT AVAILABLE SLOTS
//                // ==========================================

//                var sortedSlots = availableSlots
//                    .OrderBy(x => x.ClassDate)
//                    .ThenBy(x => x.Time)
//                    .ToList();

//                // ==========================================
//                // STEP 11: RETURN RESPONSE
//                // ==========================================

//                return Ok(new
//                {
//                    requestId = request.RequestId,

//                    requestType = requestType,

//                    originalClassDate = originalDate,

//                    originalDay = originalDay,

//                    totalAvailableSlots = sortedSlots.Count,

//                    availableSlots = sortedSlots
//                });
//            }
//            catch (Exception ex)
//            {
//                return StatusCode(500, new
//                {
//                    message = "Error getting available slots.",
//                    error = ex.Message
//                });
//            }
//        }

//        // ============================================================
//        // 2. CREATE RE-SCHEDULE REQUEST (STUDENT)
//        // ============================================================

//        [HttpPost("create-reschedule")]
//        public async Task<IActionResult> CreateReschedule([FromBody] RescheduleRequestDto dto)
//        {
//            try
//            {
//                // ==========================================
//                // STEP 1: GET ORIGINAL REQUEST
//                // ==========================================

//                var oldRequest = await db.Requests
//                    .FirstOrDefaultAsync(x =>
//                        x.RequestId == dto.ParentRequestId);

//                if (oldRequest == null)
//                    return NotFound("Original class not found.");

//                if (!oldRequest.ClassDate.HasValue)
//                    return BadRequest("Original class date is missing.");

//                // Only an accepted (upcoming) class can be rescheduled or
//                // pre-scheduled. Rescheduling a class that is already
//                // "Complete" (held) or already superseded would create a
//                // duplicate class and inflate the total classes to hold.
//                if (oldRequest.Status != "Accepted")
//                {
//                    return BadRequest(
//                        "Only accepted (upcoming) classes can be rescheduled or pre-scheduled.");
//                }

//                if (string.IsNullOrWhiteSpace(dto.Time) ||
//                    string.IsNullOrWhiteSpace(dto.Day))
//                {
//                    return BadRequest("Day and time are required.");
//                }

//                // ==========================================
//                // STEP 2: GET ORIGINAL AND SELECTED DATE
//                // ==========================================

//                DateOnly originalDate = oldRequest.ClassDate.Value;

//                DateOnly newDate =
//                    DateOnly.FromDateTime(dto.NewClassDate);

//                DateOnly today =
//                    DateOnly.FromDateTime(DateTime.Today);

//                string expectedDay =
//                    NormalizeDay(originalDate.DayOfWeek.ToString());

//                string selectedDay = NormalizeDay(dto.Day);

//                string selectedTime = NormalizeTime(dto.Time);

//                // ==========================================
//                // STEP 3: VALIDATE RESCHEDULE DATE
//                // ==========================================

//                if (newDate <= today || newDate <= originalDate)
//                {
//                    return BadRequest(
//                        "Rescheduled date must be after today and the original class date.");
//                }

//                if (NormalizeDay(newDate.DayOfWeek.ToString()) != expectedDay)
//                {
//                    return BadRequest(
//                        "Selected date must have the same weekday as the original class.");
//                }

//                if (selectedDay != expectedDay)
//                {
//                    return BadRequest(
//                        "Selected day does not match the original class weekday.");
//                }

//                // ==========================================
//                // STEP 4: GET TUTOR SCHEDULES
//                // ==========================================

//                var tutorSchedules = await db.Schedules
//                    .AsNoTracking()
//                    .Where(x => x.TutorId == oldRequest.TutorId)
//                    .ToListAsync();

//                // ==========================================
//                // STEP 5: GET STUDENT SCHEDULES
//                // ==========================================

//                var studentSchedules = await db.StudentSchedules
//                    .AsNoTracking()
//                    .Where(x => x.StudentId == oldRequest.StudentId)
//                    .ToListAsync();

//                // ==========================================
//                // STEP 6: CHECK TUTOR AVAILABILITY
//                // ==========================================

//                bool tutorAvailable = tutorSchedules.Any(x =>
//                    NormalizeDay(x.Day) == selectedDay &&
//                    NormalizeTime(x.Time) == selectedTime
//                );

//                // ==========================================
//                // STEP 7: CHECK STUDENT AVAILABILITY
//                // ==========================================

//                bool studentAvailable = studentSchedules.Any(x =>
//                    NormalizeDay(x.Day) == selectedDay &&
//                    NormalizeTime(x.Time) == selectedTime
//                );

//                if (!tutorAvailable || !studentAvailable)
//                {
//                    return BadRequest(
//                        "Selected slot is not available for both tutor and student.");
//                }

//                // ==========================================
//                // STEP 8: CHECK ACCEPTED CLASS CONFLICT
//                // ==========================================

//                var bookedRequests = await db.Requests
//                    .AsNoTracking()
//                    .Where(x =>
//                        x.Status == "Accepted" &&
//                        x.RequestId != oldRequest.RequestId &&
//                        x.ClassDate == newDate &&
//                        (
//                            x.TutorId == oldRequest.TutorId ||
//                            x.StudentId == oldRequest.StudentId
//                        ))
//                    .ToListAsync();

//                bool slotBusy = bookedRequests.Any(x =>
//                    NormalizeTime(x.Time) == selectedTime
//                );

//                if (slotBusy)
//                {
//                    return BadRequest(
//                        "Selected slot is already booked.");
//                }

//                // ==========================================
//                // STEP 9: CHECK DUPLICATE PENDING REQUEST
//                // ==========================================

//                bool pendingExists = await db.Requests.AnyAsync(x =>
//                    x.ParentRequestId == dto.ParentRequestId &&
//                    x.RequestType == "Reschedule" &&
//                    (
//                        x.Status == "Pending" ||
//                        x.Status == "RequestedByStudent"
//                    ));

//                if (pendingExists)
//                {
//                    return BadRequest(
//                        "A reschedule request is already pending.");
//                }

//                // ==========================================
//                // STEP 10: CREATE NEW REQUEST
//                // ==========================================

//                var newRequest = new Request
//                {
//                    StudentId = oldRequest.StudentId,

//                    TutorId = oldRequest.TutorId,

//                    CourseId = oldRequest.CourseId,

//                    Day = originalDate.DayOfWeek.ToString(),

//                    Time = dto.Time,

//                    ClassDate = newDate,

//                    OriginalClassDate = originalDate,

//                    Status = "RequestedByStudent",

//                    RequestType = "Reschedule",

//                    ParentRequestId = oldRequest.RequestId,

//                    RequestDate = DateTime.Now,

//                    // COPY ORIGINAL REQUEST DETAILS

//                    LearningMode = oldRequest.LearningMode,

//                    LearningDuration = oldRequest.LearningDuration,

//                    LearningDurationUnit = oldRequest.LearningDurationUnit,

//                    RequestGroupId = oldRequest.RequestGroupId,

//                    TutorSequence = oldRequest.TutorSequence,

//                    StudyGroupId = oldRequest.StudyGroupId
//                };

//                // SUPERSEDED ORIGINAL CLASS:
//                // The original class is replaced by this new request.
//                // Mark it "Rescheduled" so it is no longer counted as a
//                // class to hold (prevents 16 -> 17 duplicate class bug).
//                oldRequest.Status = "Rescheduled";

//                db.Requests.Add(newRequest);

//                await db.SaveChangesAsync();

//                // ==========================================
//                // STEP 11: RESPONSE
//                // ==========================================

//                return Ok(new
//                {
//                    message = "Reschedule request sent successfully.",

//                    requestId = newRequest.RequestId,

//                    parentRequestId = oldRequest.RequestId,

//                    parent_status = oldRequest.Status,

//                    originalClassDate = originalDate,

//                    newClassDate = newDate,

//                    day = newRequest.Day,

//                    time = newRequest.Time,

//                    status = newRequest.Status
//                });
//            }
//            catch (Exception ex)
//            {
//                return StatusCode(500, new
//                {
//                    message = "Error creating reschedule request.",
//                    error = ex.Message
//                });
//            }
//        }

//        // ============================================================
//        // 3. CREATE PRE-SCHEDULE REQUEST (STUDENT)
//        // ============================================================

//        [HttpPost("create-preschedule")]
//        public async Task<IActionResult> CreatePreschedule([FromBody] RescheduleRequestDto dto)
//        {
//            try
//            {
//                // ==========================================
//                // STEP 1: GET ORIGINAL REQUEST
//                // ==========================================

//                var oldRequest = await db.Requests
//                    .FirstOrDefaultAsync(x =>
//                        x.RequestId == dto.ParentRequestId);

//                if (oldRequest == null)
//                    return NotFound("Original class not found.");

//                if (!oldRequest.ClassDate.HasValue)
//                    return BadRequest("Original class date is missing.");

//                // Only an accepted (upcoming) class can be rescheduled or
//                // pre-scheduled. Rescheduling a class that is already
//                // "Complete" (held) or already superseded would create a
//                // duplicate class and inflate the total classes to hold.
//                if (oldRequest.Status != "Accepted")
//                {
//                    return BadRequest(
//                        "Only accepted (upcoming) classes can be rescheduled or pre-scheduled.");
//                }

//                if (string.IsNullOrWhiteSpace(dto.Time) ||
//                    string.IsNullOrWhiteSpace(dto.Day))
//                {
//                    return BadRequest("Day and time are required.");
//                }

//                // ==========================================
//                // STEP 2: GET ORIGINAL AND SELECTED DATE
//                // ==========================================

//                DateOnly originalDate = oldRequest.ClassDate.Value;

//                DateOnly newDate =
//                    DateOnly.FromDateTime(dto.NewClassDate);

//                DateOnly today =
//                    DateOnly.FromDateTime(DateTime.Today);

//                string expectedDay =
//                    NormalizeDay(originalDate.DayOfWeek.ToString());

//                string selectedDay = NormalizeDay(dto.Day);

//                string selectedTime = NormalizeTime(dto.Time);

//                // ==========================================
//                // STEP 3: VALIDATE PRESCHEDULE DATE
//                // ==========================================

//                if (newDate < today)
//                {
//                    return BadRequest(
//                        "You cannot select a date in the past.");
//                }

//                if (newDate >= originalDate)
//                {
//                    return BadRequest(
//                        "Pre-scheduled date must be before the original class date.");
//                }

//                if (NormalizeDay(newDate.DayOfWeek.ToString()) != expectedDay)
//                {
//                    return BadRequest(
//                        "Selected date must have the same weekday as the original class.");
//                }

//                if (selectedDay != expectedDay)
//                {
//                    return BadRequest(
//                        "Selected day does not match the original class weekday.");
//                }

//                // ==========================================
//                // STEP 4: GET TUTOR SCHEDULES
//                // ==========================================

//                var tutorSchedules = await db.Schedules
//                    .AsNoTracking()
//                    .Where(x => x.TutorId == oldRequest.TutorId)
//                    .ToListAsync();

//                // ==========================================
//                // STEP 5: GET STUDENT SCHEDULES
//                // ==========================================

//                var studentSchedules = await db.StudentSchedules
//                    .AsNoTracking()
//                    .Where(x => x.StudentId == oldRequest.StudentId)
//                    .ToListAsync();

//                // ==========================================
//                // STEP 6: CHECK TUTOR AVAILABILITY
//                // ==========================================

//                bool tutorAvailable = tutorSchedules.Any(x =>
//                    NormalizeDay(x.Day) == selectedDay &&
//                    NormalizeTime(x.Time) == selectedTime
//                );

//                // ==========================================
//                // STEP 7: CHECK STUDENT AVAILABILITY
//                // ==========================================

//                bool studentAvailable = studentSchedules.Any(x =>
//                    NormalizeDay(x.Day) == selectedDay &&
//                    NormalizeTime(x.Time) == selectedTime
//                );

//                if (!tutorAvailable || !studentAvailable)
//                {
//                    return BadRequest(
//                        "Selected slot is not available for both tutor and student.");
//                }

//                // ==========================================
//                // STEP 8: CHECK ACCEPTED CLASS CONFLICT
//                // ==========================================

//                var bookedRequests = await db.Requests
//                    .AsNoTracking()
//                    .Where(x =>
//                        x.Status == "Accepted" &&
//                        x.RequestId != oldRequest.RequestId &&
//                        x.ClassDate == newDate &&
//                        (
//                            x.TutorId == oldRequest.TutorId ||
//                            x.StudentId == oldRequest.StudentId
//                        ))
//                    .ToListAsync();

//                bool slotBusy = bookedRequests.Any(x =>
//                    NormalizeTime(x.Time) == selectedTime
//                );

//                if (slotBusy)
//                {
//                    return BadRequest(
//                        "Selected slot is already booked.");
//                }

//                // ==========================================
//                // STEP 9: CHECK DUPLICATE PENDING REQUEST
//                // ==========================================

//                bool pendingExists = await db.Requests.AnyAsync(x =>
//                    x.ParentRequestId == dto.ParentRequestId &&
//                    x.RequestType == "Preschedule" &&
//                    (
//                        x.Status == "Pending" ||
//                        x.Status == "RequestedByStudent"
//                    ));

//                if (pendingExists)
//                {
//                    return BadRequest(
//                        "A preschedule request is already pending.");
//                }

//                // ==========================================
//                // STEP 10: CREATE NEW REQUEST
//                // ==========================================

//                var newRequest = new Request
//                {
//                    StudentId = oldRequest.StudentId,

//                    TutorId = oldRequest.TutorId,

//                    CourseId = oldRequest.CourseId,

//                    Day = originalDate.DayOfWeek.ToString(),

//                    Time = dto.Time,

//                    ClassDate = newDate,

//                    OriginalClassDate = originalDate,

//                    Status = "RequestedByStudent",

//                    RequestType = "Preschedule",

//                    ParentRequestId = oldRequest.RequestId,

//                    RequestDate = DateTime.Now,

//                    // COPY ORIGINAL REQUEST DETAILS

//                    LearningMode = oldRequest.LearningMode,

//                    LearningDuration = oldRequest.LearningDuration,

//                    LearningDurationUnit = oldRequest.LearningDurationUnit,

//                    RequestGroupId = oldRequest.RequestGroupId,

//                    TutorSequence = oldRequest.TutorSequence,

//                    StudyGroupId = oldRequest.StudyGroupId
//                };

//                // SUPERSEDED ORIGINAL CLASS:
//                // The original class is replaced by this new request.
//                // Mark it "Rescheduled" so it is no longer counted as a
//                // class to hold (prevents 16 -> 17 duplicate class bug).
//                oldRequest.Status = "Rescheduled";

//                db.Requests.Add(newRequest);

//                await db.SaveChangesAsync();

//                // ==========================================
//                // STEP 11: RESPONSE
//                // ==========================================

//                return Ok(new
//                {
//                    message = "Preschedule request sent successfully.",

//                    requestId = newRequest.RequestId,

//                    parentRequestId = oldRequest.RequestId,

//                    parent_status = oldRequest.Status,

//                    originalClassDate = originalDate,

//                    newClassDate = newDate,

//                    day = newRequest.Day,

//                    time = newRequest.Time,

//                    status = newRequest.Status
//                });
//            }
//            catch (Exception ex)
//            {
//                return StatusCode(500, new
//                {
//                    message = "Error creating preschedule request.",
//                    error = ex.Message
//                });
//            }
//        }

//        [Authorize]
//        [HttpGet("my-profile")]
//        public async Task<IActionResult> GetStudentProfile()
//        {
//            try
//            {
//                var userIdClaim = User.FindFirst(ClaimTypes.NameIdentifier);

//                if (userIdClaim == null)
//                    return Unauthorized(new { message = "Invalid token" });

//                int userId = int.Parse(userIdClaim.Value);

//                var studentData = await db.Students
//                    .Include(s => s.User)
//                    .Where(s => s.UserId == userId)
//                    .Select(s => new
//                    {
//                        student_id = s.StudentId,
//                        full_name = s.User.FullName,
//                        email = s.User.Email,
//                        cnic = s.User.Cnic,
//                        phone = s.User.Phone,
//                        location = s.Location,
//                        latitude = s.Latitude,
//                        longitude = s.Longitude
//                    })
//                    .FirstOrDefaultAsync();

//                if (studentData == null)
//                    return NotFound(new { message = "Student not found" });

//                return Ok(studentData);
//            }
//            catch (Exception ex)
//            {
//                Console.WriteLine("ERROR: " + ex.Message);

//                return StatusCode(500, new
//                {
//                    message = "Internal server error",
//                    error = ex.Message
//                });
//            }
//        }

//        //Accept re-Schedule request sended by Tutor
//        [HttpPost("accept-reschedule/{requestId}")]
//        public async Task<IActionResult> AcceptReschedule(int requestId)
//        {
//            var newRequest = await db.Requests
//                .FirstOrDefaultAsync(x => x.RequestId == requestId);

//            if (newRequest == null)
//                return NotFound();

//            var oldRequest = await db.Requests
//                .FirstOrDefaultAsync(x =>
//                    x.RequestId == newRequest.ParentRequestId);

//            if (oldRequest == null)
//                return NotFound("Old request not found");

//            // ACCEPT NEW CLASS
//            newRequest.Status = "Accepted";

//            // OLD CLASS REPLACED
//            oldRequest.Status = "Rescheduled";

//            await db.SaveChangesAsync();
//            await _notificationService.TryNotifyClassRescheduledAsync(newRequest.RequestId);

//            return Ok(new
//            {
//                message = "Class rescheduled successfully"
//            });
//        }

//        [HttpPost("accept-preschedule/{requestId}")]
//        public async Task<IActionResult> AcceptPreschedule(int requestId)
//        {
//            var request = await db.Requests
//                .FirstOrDefaultAsync(x => x.RequestId == requestId);

//            if (request == null)
//                return NotFound();

//            request.Status = "Accepted";

//            await db.SaveChangesAsync();
//            await _notificationService.TryNotifyClassRescheduledAsync(request.RequestId);

//            return Ok(new
//            {
//                message = "Pre-schedule accepted successfully"
//            });
//        }

//        [Authorize]
//        [HttpGet("pre-reschedule-requests")]
//        public async Task<IActionResult> GetPreRescheduleRequests()
//        {
//            try
//            {
//                // =====================================
//                // STEP 1: GET USER ID FROM TOKEN
//                // =====================================

//                var userIdClaim =
//                    User.FindFirst(ClaimTypes.NameIdentifier);

//                if (userIdClaim == null)
//                {
//                    return Unauthorized(new
//                    {
//                        message = "Invalid token"
//                    });
//                }

//                int userId = int.Parse(userIdClaim.Value);

//                // =====================================
//                // STEP 2: GET STUDENT
//                // =====================================

//                var student = await db.Students
//                    .AsNoTracking()
//                    .FirstOrDefaultAsync(x =>
//                        x.UserId == userId);

//                if (student == null)
//                {
//                    return NotFound(new
//                    {
//                        message = "Student not found"
//                    });
//                }

//                // =====================================
//                // STEP 3: GET RESCHEDULE / PRESCHEDULE
//                // REQUESTS WITH ORIGINAL CLASS DATE
//                // =====================================

//                var requests = await (

//                    from r in db.Requests

//                    join c in db.Courses
//                        on r.CourseId equals c.CourseId

//                    join t in db.Tutors
//                        on r.TutorId equals t.TutorId

//                    join u in db.Users
//                        on t.UserId equals u.UserId

//                    // LEFT JOIN ORIGINAL REQUEST
//                    join originalRequest in db.Requests
//                        on r.ParentRequestId equals
//                           (int?)originalRequest.RequestId
//                        into originalRequests

//                    from originalRequest in originalRequests.DefaultIfEmpty()

//                    where
//                        r.StudentId == student.StudentId
//                        &&
//                        r.Status == "RequestedByTutor"
//                        &&
//                        (
//                            r.RequestType == "Reschedule"
//                            ||
//                            r.RequestType == "Preschedule"
//                        )

//                    orderby r.RequestDate descending

//                    select new
//                    {
//                        request_id = r.RequestId,

//                        parent_request_id = r.ParentRequestId,

//                        tutor_name = u.FullName,

//                        course_name = c.CourseTitle,

//                        day = r.Day,

//                        time = r.Time,

//                        // Newly selected class date
//                        class_date = r.ClassDate,

//                        // Original class date:
//                        // First use original_class_date column.
//                        // If NULL, get date from parent request.
//                        original_class_date =
//                            r.OriginalClassDate ??
//                            (originalRequest != null
//                                ? originalRequest.ClassDate
//                                : null),

//                        request_type = r.RequestType,

//                        status = r.Status,

//                        request_date = r.RequestDate
//                    }

//                ).ToListAsync();

//                // =====================================
//                // STEP 4: RETURN RESPONSE
//                // =====================================

//                return Ok(new
//                {
//                    totalRequests = requests.Count,

//                    requests = requests
//                });
//            }
//            catch (Exception ex)
//            {
//                return StatusCode(500, new
//                {
//                    message = "Error getting reschedule requests.",

//                    error = ex.Message,

//                    inner =
//                        ex.InnerException != null
//                            ? ex.InnerException.Message
//                            : ""
//                });
//            }
//        }

//        [HttpPost("reject-request/{requestId}")]
//        public async Task<IActionResult> RejectRequest(int requestId)
//        {
//            var request = await db.Requests
//                .FirstOrDefaultAsync(x => x.RequestId == requestId);

//            if (request == null)
//                return NotFound("Request not found");

//            request.Status = "Rejected";

//            // RESTORE THE ORIGINAL CLASS:
//            // The reschedule/preschedule request was rejected, so the
//            // original class (marked "Rescheduled" when the request was
//            // created) must come back as an accepted class.
//            var parent = await db.Requests
//                .FirstOrDefaultAsync(x =>
//                    x.RequestId == request.ParentRequestId);

//            if (parent != null && parent.Status == "Rescheduled")
//            {
//                parent.Status = "Accepted";
//            }

//            await db.SaveChangesAsync();

//            return Ok(new
//            {
//                message = "Request rejected successfully"
//            });
//        }

//        [Authorize]
//        [HttpGet("student-class-history")]
//        public async Task<IActionResult> GetStudentClassHistory()
//        {
//            try
//            {
//                // Get Logged-in User ID from Token
//                var userIdClaim = User.FindFirst(ClaimTypes.NameIdentifier);

//                if (userIdClaim == null)
//                {
//                    return Unauthorized(new
//                    {
//                        success = false,
//                        message = "Invalid token"
//                    });
//                }

//                int userId = Convert.ToInt32(userIdClaim.Value);

//                // Find Student using UserId
//                var student = await db.Students
//                    .FirstOrDefaultAsync(s => s.UserId == userId);

//                if (student == null)
//                {
//                    return NotFound(new
//                    {
//                        success = false,
//                        message = "Student not found"
//                    });
//                }

//                int studentId = student.StudentId;

//                // Fetch Completed Classes
//                var history = await (
//                    from r in db.Requests

//                    join t in db.Tutors
//                        on r.TutorId equals t.TutorId

//                    join tu in db.Users
//                        on t.UserId equals tu.UserId

//                    join c in db.Courses
//                        on r.CourseId equals c.CourseId

//                    where r.StudentId == studentId
//                          && r.Status == "Complete"

//                    orderby r.ClassDate descending

//                    select new
//                    {
//                        request_id = r.RequestId,

//                        tutor_id = t.TutorId,
//                        tutor_name = tu.FullName,

//                        student_id = r.StudentId,

//                        course_id = c.CourseId,
//                        course_name = c.CourseTitle,

//                        status = r.Status,
//                        request_type = r.RequestType,

//                        class_date = r.ClassDate,
//                        day = r.Day,
//                        time = r.Time,

//                        request_date = r.RequestDate
//                    }

//                ).ToListAsync();

//                return Ok(new
//                {
//                    success = true,
//                    message = "Student class history fetched successfully",
//                    data = history
//                });
//            }
//            catch (Exception ex)
//            {
//                return StatusCode(500, new
//                {
//                    success = false,
//                    message = ex.Message
//                });
//            }
//        }

//        [Authorize]
//        [HttpGet("my-tutors")]
//        public async Task<IActionResult> GetMyTutors()
//        {
//            var userIdClaim = User.FindFirst(ClaimTypes.NameIdentifier);

//            if (userIdClaim == null)
//                return Unauthorized(new { message = "Invalid token" });

//            int userId = int.Parse(userIdClaim.Value);

//            var student = await db.Students
//                .FirstOrDefaultAsync(s => s.UserId == userId);

//            if (student == null)
//                return NotFound(new { message = "Student not found" });

//            var tutors = await db.Requests
//                .Where(r =>
//                    r.StudentId == student.StudentId &&
//                    (r.Status == "Accepted" || r.Status == "Complete"))
//                .Select(r => new StudentTutorCourseDto
//                {
//                    TutorId = r.Tutor.TutorId,

//                    TutorName = r.Tutor.User.FullName,

//                    CourseId = r.CourseId.Value,

//                    CourseName = r.Course.CourseTitle,

//                    IsCompleted = db.TutorCourses
//                        .Where(tc =>
//                            tc.TutorId == r.TutorId &&
//                            tc.CourseId == r.CourseId)
//                        .Select(tc => tc.IsCompleted)
//                        .FirstOrDefault(),

//                    CompletedDate = db.TutorCourses
//                        .Where(tc =>
//                            tc.TutorId == r.TutorId &&
//                            tc.CourseId == r.CourseId)
//                        .Select(tc => tc.CompletedDate)
//                        .FirstOrDefault(),

//                    FeedbackGiven =
//                        db.Feedbacks.Any(f =>
//                            f.StudentId == student.StudentId &&
//                            f.TutorId == r.TutorId &&
//                            f.CourseId == r.CourseId &&
//                            f.FeedbackBy == "Student"),

//                    Grade = db.StudentCourses
//                        .Where(sc =>
//                            sc.StudentId == student.StudentId &&
//                            sc.CourseId == r.CourseId)
//                        .Select(sc => sc.Grade)
//                        .FirstOrDefault()
//                })
//                .Distinct()
//                .ToListAsync();

//            return Ok(tutors);
//        }

//        [Authorize]
//        [HttpPost("save-grade")]
//        public async Task<IActionResult> SaveGrade([FromBody] StudentGradeRequest request)
//        {
//            try
//            {
//                var userIdClaim = User.FindFirst(ClaimTypes.NameIdentifier);

//                if (userIdClaim == null)
//                {
//                    return Unauthorized(new
//                    {
//                        success = false,
//                        message = "Invalid token"
//                    });
//                }

//                int userId = int.Parse(userIdClaim.Value);

//                var student = await db.Students
//                    .FirstOrDefaultAsync(x => x.UserId == userId);

//                if (student == null)
//                {
//                    return NotFound(new
//                    {
//                        success = false,
//                        message = "Student not found."
//                    });
//                }

//                if (string.IsNullOrWhiteSpace(request.Grade))
//                {
//                    return BadRequest(new
//                    {
//                        success = false,
//                        message = "Grade is required."
//                    });
//                }

//                var studentCourse = await db.StudentCourses
//                    .FirstOrDefaultAsync(x =>
//                        x.StudentId == student.StudentId &&
//                        x.CourseId == request.CourseId);

//                if (studentCourse == null)
//                {
//                    studentCourse = new StudentCourse
//                    {
//                        StudentId = student.StudentId,
//                        CourseId = request.CourseId,
//                        Grade = request.Grade.Trim().ToUpper()
//                    };

//                    db.StudentCourses.Add(studentCourse);
//                }
//                else
//                {
//                    studentCourse.Grade = request.Grade.Trim().ToUpper();
//                }

//                await db.SaveChangesAsync();

//                return Ok(new
//                {
//                    success = true,
//                    message = "Grade saved successfully.",
//                    grade = studentCourse.Grade
//                });
//            }
//            catch (Exception ex)
//            {
//                return StatusCode(500, new
//                {
//                    success = false,
//                    message = ex.Message
//                });
//            }
//        }
//        [Authorize]
//        [HttpPost("give-feedback")]
//        public async Task<IActionResult> GiveFeedback([FromBody] StudentFeedbackRequest request)
//        {
//            var userIdClaim = User.FindFirst(ClaimTypes.NameIdentifier);

//            if (userIdClaim == null)
//                return Unauthorized(new { message = "Invalid token" });

//            int userId = int.Parse(userIdClaim.Value);

//            var student = await db.Students
//                .FirstOrDefaultAsync(s => s.UserId == userId);

//            if (student == null)
//                return NotFound();

//            bool exists = await db.Feedbacks.AnyAsync(f =>
//                f.StudentId == student.StudentId &&
//                f.TutorId == request.TutorId &&
//                f.CourseId == request.CourseId &&
//                f.FeedbackBy == "Student");

//            if (exists)
//            {
//                return BadRequest(new
//                {
//                    message = "Feedback already submitted"
//                });
//            }

//            Feedback feedback = new Feedback
//            {
//                StudentId = student.StudentId,
//                TutorId = request.TutorId,
//                CourseId = request.CourseId,
//                Rating = request.Rating,
//                Comment = request.Comment,
//                FeedbackBy = "Student",
//                FeedbackDate = DateTime.UtcNow
//            };

//            db.Feedbacks.Add(feedback);

//            await db.SaveChangesAsync();

//            return Ok(new
//            {
//                message = "Feedback submitted successfully"
//            });
//        }

//        //tp get how many notifications
//        [HttpGet("notification-badge-count")]
//        [Authorize]
//        public async Task<IActionResult> GetNotificationBadgeCount()
//        {
//            var userIdClaim = User.FindFirst(ClaimTypes.NameIdentifier);

//            if (userIdClaim == null)
//                return Unauthorized(new
//                {
//                    message = "Invalid token"
//                });

//            int userId = int.Parse(userIdClaim.Value);

//            var student = await db.Students
//                .FirstOrDefaultAsync(s => s.UserId == userId);

//            if (student == null)
//                return NotFound(new
//                {
//                    message = "Student not found"
//                });

//            var count = await db.Requests.CountAsync(x =>
//                x.StudentId == student.StudentId &&
//                x.Status == "RequestedByTutor" &&
//                (
//                    x.RequestType == "Reschedule" ||
//                    x.RequestType == "Preschedule"
//                )
//            );

//            return Ok(new
//            {
//                count
//            });
//        }
//        // =========================================================

//        [Authorize]
//        [HttpPost("upload-course-content")]
//        [Consumes("multipart/form-data")]
//        [RequestSizeLimit(100 * 1024 * 1024)]
//        [RequestFormLimits(MultipartBodyLengthLimit = 100 * 1024 * 1024)]
//        public async Task<IActionResult> UploadCourseContent([FromForm] UploadCourseContentDto model)
//        {
//            var savedFiles = new List<string>();

//            try
//            {
//                Console.WriteLine("=================================");
//                Console.WriteLine("COURSE CONTENT UPLOAD RECEIVED");
//                Console.WriteLine("Content-Type: " + Request.ContentType);
//                Console.WriteLine("Content-Length: " + Request.ContentLength);
//                Console.WriteLine("Course ID: " + model?.course_id);
//                Console.WriteLine("Total Files: " + model?.files?.Count);
//                Console.WriteLine("=================================");

//                // =========================================
//                // 1. GET LOGGED-IN STUDENT
//                // =========================================

//                var userIdClaim =
//                    User.FindFirst(ClaimTypes.NameIdentifier)?.Value;

//                if (string.IsNullOrWhiteSpace(userIdClaim))
//                {
//                    return Unauthorized(new
//                    {
//                        message = "User is not logged in."
//                    });
//                }

//                if (!int.TryParse(userIdClaim, out int userId))
//                {
//                    return Unauthorized(new
//                    {
//                        message = "Invalid user token."
//                    });
//                }

//                var student = await db.Students
//                    .FirstOrDefaultAsync(s => s.UserId == userId);

//                if (student == null)
//                {
//                    return NotFound(new
//                    {
//                        message = "Student not found."
//                    });
//                }

//                // =========================================
//                // 2. VALIDATE COURSE
//                // =========================================

//                if (model == null || model.course_id <= 0)
//                {
//                    return BadRequest(new
//                    {
//                        message = "Invalid course ID."
//                    });
//                }

//                var course = await db.Courses
//                    .FirstOrDefaultAsync(c =>
//                        c.CourseId == model.course_id);

//                if (course == null)
//                {
//                    return NotFound(new
//                    {
//                        message = "Course not found."
//                    });
//                }

//                // =========================================
//                // 3. CHECK STUDENT ENROLLMENT
//                // =========================================

//                var studentCourse =
//                    await db.StudentCourses.FirstOrDefaultAsync(sc =>
//                        sc.StudentId == student.StudentId &&
//                        sc.CourseId == model.course_id);

//                if (studentCourse == null)
//                {
//                    return BadRequest(new
//                    {
//                        message =
//                            "Student is not enrolled in this course."
//                    });
//                }

//                // =========================================
//                // 4. VALIDATE FILES
//                // =========================================

//                if (model.files == null || model.files.Count == 0)
//                {
//                    return BadRequest(new
//                    {
//                        message = "Please select at least one file."
//                    });
//                }

//                const long maxFileSize = 100 * 1024 * 1024;
//                const long maxTotalSize = 100 * 1024 * 1024;

//                string[] allowedExtensions =
//                {
//            ".pdf",
//            ".doc",
//            ".docx",
//            ".jpg",
//            ".jpeg",
//            ".png"
//        };

//                long totalSize = 0;

//                foreach (var file in model.files)
//                {
//                    if (file == null || file.Length == 0)
//                    {
//                        return BadRequest(new
//                        {
//                            message = "One of the selected files is empty."
//                        });
//                    }

//                    if (file.Length > maxFileSize)
//                    {
//                        return BadRequest(new
//                        {
//                            message =
//                                $"File {file.FileName} exceeds 100 MB."
//                        });
//                    }

//                    totalSize += file.Length;

//                    string extension =
//                        Path.GetExtension(file.FileName)
//                            .ToLowerInvariant();

//                    if (!allowedExtensions.Contains(extension))
//                    {
//                        return BadRequest(new
//                        {
//                            message =
//                                $"File {file.FileName} has an invalid format."
//                        });
//                    }
//                }

//                if (totalSize > maxTotalSize)
//                {
//                    return BadRequest(new
//                    {
//                        message =
//                            "Total upload size cannot exceed 100 MB."
//                    });
//                }

//                // =========================================
//                // 5. SAVE ALL FILES
//                // =========================================

//                var uploadedContents =
//                    new List<StudentCourseContent>();

//                foreach (var file in model.files)
//                {
//                    Console.WriteLine("Saving: " + file.FileName);

//                    string filePath = await SaveCourseContent(
//                        file,
//                        student.StudentId,
//                        model.course_id
//                    );

//                    if (string.IsNullOrWhiteSpace(filePath) ||
//                        filePath == "Invalid")
//                    {
//                        throw new Exception(
//                            $"Unable to save file: {file.FileName}");
//                    }

//                    savedFiles.Add(filePath);

//                    var content = new StudentCourseContent
//                    {
//                        StudentId = student.StudentId,

//                        CourseId = model.course_id,

//                        // Automatically generate title
//                        // from original filename

//                        Title = Path.GetFileNameWithoutExtension(
//                            file.FileName),

//                        Description =
//                            string.IsNullOrWhiteSpace(model.description)
//                                ? null
//                                : model.description.Trim(),

//                        FileName = Path.GetFileName(file.FileName),

//                        FilePath = filePath,

//                        UploadedDate = DateTime.Now
//                    };

//                    uploadedContents.Add(content);
//                }

//                // =========================================
//                // 6. SAVE DATABASE RECORDS
//                // =========================================

//                db.StudentCourseContents.AddRange(uploadedContents);

//                await db.SaveChangesAsync();

//                Console.WriteLine(
//                    "ALL COURSE CONTENT SAVED SUCCESSFULLY");

//                // =========================================
//                // 7. RESPONSE
//                // =========================================

//                return Ok(new
//                {
//                    status = "Success",

//                    message =
//                        "All course content uploaded successfully.",

//                    totalUploaded = uploadedContents.Count,

//                    data = uploadedContents.Select(c => new
//                    {
//                        content_id = c.ContentId,

//                        student_id = c.StudentId,

//                        course_id = c.CourseId,

//                        course_title = course.CourseTitle,

//                        title = c.Title,

//                        description = c.Description,

//                        file_name = c.FileName,

//                        file_path = c.FilePath,

//                        uploaded_date = c.UploadedDate
//                    }).ToList()
//                });
//            }
//            catch (Exception ex)
//            {
//                Console.WriteLine("=================================");
//                Console.WriteLine("COURSE CONTENT UPLOAD ERROR");
//                Console.WriteLine(ex.ToString());
//                Console.WriteLine("=================================");

//                // =========================================
//                // ROLLBACK PHYSICAL FILES
//                // =========================================

//                foreach (var path in savedFiles)
//                {
//                    DeletePhysicalCourseContentFile(path);
//                }

//                return StatusCode(500, new
//                {
//                    message =
//                        ex.InnerException?.Message ?? ex.Message
//                });
//            }
//        }


//        // =========================================================
//        // UPDATE COURSE CONTENT
//        // PUT: /api/Student/update-course-content/{contentId}
//        // =========================================================

//        [Authorize]
//        [HttpPut("update-course-content/{contentId}")]
//        [Consumes("multipart/form-data")]
//        [RequestSizeLimit(100 * 1024 * 1024)]
//        [RequestFormLimits(MultipartBodyLengthLimit = 100 * 1024 * 1024)]
//        public async Task<IActionResult> UpdateCourseContent(int contentId, [FromForm] UpdateCourseContentDto model)
//        {
//            string? newFilePath = null;

//            try
//            {
//                // =========================================
//                // 1. GET LOGGED-IN STUDENT
//                // =========================================

//                var userIdClaim =
//                    User.FindFirst(ClaimTypes.NameIdentifier)?.Value;

//                if (!int.TryParse(userIdClaim, out int userId))
//                {
//                    return Unauthorized(new
//                    {
//                        message = "Invalid user token."
//                    });
//                }

//                var student = await db.Students
//                    .FirstOrDefaultAsync(s => s.UserId == userId);

//                if (student == null)
//                {
//                    return NotFound(new
//                    {
//                        message = "Student not found."
//                    });
//                }

//                if (contentId <= 0 || model == null)
//                {
//                    return BadRequest(new
//                    {
//                        message = "Invalid request."
//                    });
//                }

//                // =========================================
//                // 2. GET STUDENT'S OWN CONTENT
//                // =========================================

//                var content = await db.StudentCourseContents
//                    .FirstOrDefaultAsync(c =>
//                        c.ContentId == contentId &&
//                        c.StudentId == student.StudentId);

//                if (content == null)
//                {
//                    return NotFound(new
//                    {
//                        message = "Course content not found."
//                    });
//                }

//                // =========================================
//                // 3. UPDATE TITLE
//                // =========================================

//                if (model.title != null)
//                {
//                    if (string.IsNullOrWhiteSpace(model.title))
//                    {
//                        return BadRequest(new
//                        {
//                            message = "Title cannot be empty."
//                        });
//                    }

//                    content.Title = model.title.Trim();
//                }

//                // =========================================
//                // 4. UPDATE DESCRIPTION
//                // =========================================

//                if (model.description != null)
//                {
//                    content.Description =
//                        string.IsNullOrWhiteSpace(model.description)
//                            ? null
//                            : model.description.Trim();
//                }

//                // =========================================
//                // 5. REPLACE FILE IF SELECTED
//                // =========================================

//                string? oldFilePath = null;

//                if (model.file != null)
//                {
//                    const long maxFileSize = 100 * 1024 * 1024;

//                    string[] allowedExtensions =
//                    {
//                ".pdf",
//                ".doc",
//                ".docx",
//                ".jpg",
//                ".jpeg",
//                ".png"
//            };

//                    if (model.file.Length == 0)
//                    {
//                        return BadRequest(new
//                        {
//                            message = "Selected file is empty."
//                        });
//                    }

//                    if (model.file.Length > maxFileSize)
//                    {
//                        return BadRequest(new
//                        {
//                            message = "File cannot exceed 100 MB."
//                        });
//                    }

//                    string extension =
//                        Path.GetExtension(model.file.FileName)
//                            .ToLowerInvariant();

//                    if (!allowedExtensions.Contains(extension))
//                    {
//                        return BadRequest(new
//                        {
//                            message = "Invalid file format."
//                        });
//                    }

//                    // Save new file first

//                    newFilePath = await SaveCourseContent(
//                        model.file,
//                        student.StudentId,
//                        content.CourseId
//                    );

//                    if (string.IsNullOrWhiteSpace(newFilePath) ||
//                        newFilePath == "Invalid")
//                    {
//                        newFilePath = null;

//                        return BadRequest(new
//                        {
//                            message = "Unable to upload new file."
//                        });
//                    }

//                    oldFilePath = content.FilePath;

//                    content.FileName =
//                        Path.GetFileName(model.file.FileName);

//                    content.FilePath = newFilePath;

//                    // Generate title automatically if not provided

//                    if (string.IsNullOrWhiteSpace(model.title))
//                    {
//                        content.Title =
//                            Path.GetFileNameWithoutExtension(
//                                model.file.FileName);
//                    }
//                }

//                // =========================================
//                // 6. SAVE DATABASE CHANGES
//                // =========================================

//                await db.SaveChangesAsync();

//                // Database save successful.
//                // New file is now being used.

//                newFilePath = null;

//                // =========================================
//                // 7. DELETE OLD FILE
//                // =========================================

//                if (!string.IsNullOrWhiteSpace(oldFilePath))
//                {
//                    DeletePhysicalCourseContentFile(oldFilePath);
//                }

//                // =========================================
//                // 8. RESPONSE
//                // =========================================

//                return Ok(new
//                {
//                    status = "Success",

//                    message = "Course content updated successfully.",

//                    data = new
//                    {
//                        content_id = content.ContentId,

//                        student_id = content.StudentId,

//                        course_id = content.CourseId,

//                        title = content.Title,

//                        description = content.Description,

//                        file_name = content.FileName,

//                        file_path = content.FilePath,

//                        uploaded_date = content.UploadedDate
//                    }
//                });
//            }
//            catch (Exception ex)
//            {
//                // Remove new file if database update fails

//                if (!string.IsNullOrEmpty(newFilePath))
//                {
//                    DeletePhysicalCourseContentFile(newFilePath);
//                }

//                Console.WriteLine(
//                    "UPDATE COURSE CONTENT ERROR: " + ex);

//                return StatusCode(500, new
//                {
//                    message =
//                        ex.InnerException?.Message ?? ex.Message
//                });
//            }
//        }

//        // =========================================================
//        // STUDENT GET OWN COURSE CONTENT
//        // GET: /api/Student/my-course-content/{courseId}
//        // =========================================================

//        [Authorize]
//        [HttpGet("my-course-content/{courseId}")]
//        public async Task<IActionResult> GetMyCourseContent(int courseId)
//        {
//            try
//            {
//                // 1. GET LOGGED-IN STUDENT

//                var userIdClaim =
//                    User.FindFirst(ClaimTypes.NameIdentifier)?.Value;

//                if (!int.TryParse(userIdClaim, out int userId))
//                {
//                    return Unauthorized(new
//                    {
//                        message = "Invalid user token."
//                    });
//                }

//                var student = await db.Students
//                    .FirstOrDefaultAsync(s => s.UserId == userId);

//                if (student == null)
//                {
//                    return NotFound(new
//                    {
//                        message = "Student not found."
//                    });
//                }

//                // 2. VALIDATE COURSE ID

//                if (courseId <= 0)
//                {
//                    return BadRequest(new
//                    {
//                        message = "Invalid course ID."
//                    });
//                }

//                // 3. GET CONTENT

//                var content = await db.StudentCourseContents
//                    .Where(c =>
//                        c.StudentId == student.StudentId &&
//                        c.CourseId == courseId)
//                    .OrderByDescending(c => c.UploadedDate)
//                    .Select(c => new
//                    {
//                        content_id = c.ContentId,

//                        student_id = c.StudentId,

//                        course_id = c.CourseId,

//                        course_title = c.Course.CourseTitle,

//                        title = c.Title,

//                        description = c.Description,

//                        file_name = c.FileName,

//                        file_path = c.FilePath,

//                        uploaded_date = c.UploadedDate
//                    })
//                    .ToListAsync();

//                // 4. RESPONSE

//                return Ok(new
//                {
//                    status = "Success",

//                    count = content.Count,

//                    data = content
//                });
//            }
//            catch (Exception ex)
//            {
//                return StatusCode(500, new
//                {
//                    message =
//                        ex.InnerException?.Message ?? ex.Message
//                });
//            }
//        }

//        // =========================================================
//        // DELETE COURSE CONTENT
//        // DELETE: /api/Student/delete-course-content/{contentId}
//        // =========================================================

//        [Authorize]
//        [HttpDelete("delete-course-content/{contentId}")]
//        public async Task<IActionResult> DeleteCourseContent(int contentId)
//        {
//            try
//            {
//                // 1. GET LOGGED-IN STUDENT

//                var userIdClaim =
//                    User.FindFirst(ClaimTypes.NameIdentifier)?.Value;

//                if (!int.TryParse(userIdClaim, out int userId))
//                {
//                    return Unauthorized(new
//                    {
//                        message = "Invalid user token."
//                    });
//                }

//                var student = await db.Students
//                    .FirstOrDefaultAsync(s => s.UserId == userId);

//                if (student == null)
//                {
//                    return NotFound(new
//                    {
//                        message = "Student not found."
//                    });
//                }

//                // 2. VALIDATE CONTENT ID

//                if (contentId <= 0)
//                {
//                    return BadRequest(new
//                    {
//                        message = "Invalid content ID."
//                    });
//                }

//                // 3. FIND STUDENT'S OWN CONTENT

//                var content = await db.StudentCourseContents
//                    .FirstOrDefaultAsync(c =>
//                        c.ContentId == contentId &&
//                        c.StudentId == student.StudentId);

//                if (content == null)
//                {
//                    return NotFound(new
//                    {
//                        message = "Course content not found."
//                    });
//                }

//                // 4. SAVE OLD FILE PATH

//                string oldFilePath = content.FilePath;

//                // 5. DELETE DATABASE RECORD

//                db.StudentCourseContents.Remove(content);

//                await db.SaveChangesAsync();

//                // 6. DELETE PHYSICAL FILE

//                DeletePhysicalCourseContentFile(oldFilePath);

//                return Ok(new
//                {
//                    status = "Success",

//                    message = "Course content deleted successfully.",

//                    content_id = contentId
//                });
//            }
//            catch (Exception ex)
//            {
//                return StatusCode(500, new
//                {
//                    message =
//                        ex.InnerException?.Message ?? ex.Message
//                });
//            }
//        }

//        // =========================================================
//        // DELETE PHYSICAL COURSE CONTENT FILE
//        // =========================================================

//        private void DeletePhysicalCourseContentFile(string? filePath)
//        {
//            try
//            {
//                if (string.IsNullOrWhiteSpace(filePath))
//                    return;

//                string webRoot = Path.GetFullPath(
//                    Path.Combine(
//                        Directory.GetCurrentDirectory(),
//                        "wwwroot"
//                    )
//                );

//                string relativePath = filePath
//                    .TrimStart('/', '\\')
//                    .Replace('/', Path.DirectorySeparatorChar);

//                string fullPath = Path.GetFullPath(
//                    Path.Combine(webRoot, relativePath)
//                );

//                // SECURITY: PREVENT DELETING OUTSIDE WWWROOT

//                string rootPrefix =
//                    webRoot.TrimEnd(Path.DirectorySeparatorChar) +
//                    Path.DirectorySeparatorChar;

//                if (!fullPath.StartsWith(
//                    rootPrefix,
//                    StringComparison.OrdinalIgnoreCase))
//                {
//                    return;
//                }

//                if (System.IO.File.Exists(fullPath))
//                {
//                    System.IO.File.Delete(fullPath);

//                    Console.WriteLine(
//                        "Physical file deleted: " + fullPath);
//                }
//            }
//            catch (Exception ex)
//            {
//                Console.WriteLine(
//                    "File deletion error: " + ex.Message);
//            }
//        }
//        // =========================================================
//        // STUDENT GET OWN FEE
//        // Only students with FeeResponsibility = ByMe
//        // =========================================================

//        [Authorize]
//        [HttpGet("student-fee")]
//        public IActionResult GetStudentFee()
//        {
//            try
//            {
//                // =====================================================
//                // 1. GET LOGGED-IN USER ID FROM JWT
//                // =====================================================

//                var userIdClaim = User.FindFirst(ClaimTypes.NameIdentifier)?.Value;

//                if (string.IsNullOrEmpty(userIdClaim))
//                {
//                    return Unauthorized("User ID not found.");
//                }

//                int userId = int.Parse(userIdClaim);


//                // =====================================================
//                // 2. GET LOGGED-IN STUDENT
//                // =====================================================

//                var student = db.Students
//                    .Include(s => s.User)
//                    .FirstOrDefault(s =>
//                        s.UserId == userId &&
//                        s.FeeResponsibility == "ByMe");

//                if (student == null)
//                {
//                    return Unauthorized(
//                        "Student not found or Fee Responsibility is not ByMe."
//                    );
//                }


//                // =====================================================
//                // 3. GET ALL FEES OF THIS STUDENT
//                // =====================================================

//                var fees = (
//                    from fee in db.StudentCourseFees

//                    join course in db.Courses
//                        on fee.CourseId equals course.CourseId

//                    join tutor in db.Tutors
//                        on fee.TutorId equals tutor.TutorId

//                    join tutorUser in db.Users
//                        on tutor.UserId equals tutorUser.UserId

//                    where fee.StudentId == student.StudentId

//                    select new
//                    {
//                        fee.FeeId,
//                        fee.CourseId,
//                        fee.TutorId,

//                        Course = course.CourseTitle,

//                        Tutor = tutorUser.FullName,

//                        TotalFee = fee.TotalFee,

//                        // Only ACCEPTED payments reduce the balance.
//                        // Legacy rows keep tutor_status = 'Received'.
//                        Paid = db.Payments
//                            .Where(p =>
//                                p.FeeId == fee.FeeId &&
//                                (p.PaymentStatus == "Accepted" ||
//                                 p.TutorStatus == "Received"))
//                            .Sum(p => (decimal?)p.Amount) ?? 0
//                    }
//                ).ToList();


//                // =====================================================
//                // 4. COURSE-WISE FEE
//                //    + Tutor bank account details (where to transfer)
//                //    + Payment history / verification status
//                //
//                // NOTE: Tutor.user_id has NO unique constraint, so one
//                // user can own more than one Tutor row. The account is
//                // resolved for the exact tutor_id FIRST, then for any
//                // Tutor row owned by the SAME user (same person).
//                // =====================================================

//                var feeTutorIds = fees
//                    .Select(x => x.TutorId)
//                    .Distinct()
//                    .ToList();

//                var tutorUserMap = db.Tutors
//                    .AsNoTracking()
//                    .Where(t => feeTutorIds.Contains(t.TutorId))
//                    .ToDictionary(
//                        t => t.TutorId,
//                        t => t.UserId);

//                var activeTutorAccounts = (
//                    from a in db.TutorPaymentAccounts

//                    join t in db.Tutors
//                        on a.TutorId equals t.TutorId

//                    where a.IsActive

//                    select new
//                    {
//                        a.AccountId,
//                        a.BankName,
//                        a.AccountHolderName,
//                        a.AccountNumber,
//                        a.AccountType,
//                        a.TutorId,
//                        UserId = t.UserId
//                    }
//                ).ToList();

//                var courseFees = fees.Select(f => new
//                {
//                    f.FeeId,
//                    f.CourseId,
//                    f.TutorId,
//                    f.Course,
//                    f.Tutor,
//                    f.TotalFee,
//                    f.Paid,

//                    Remaining = f.TotalFee - f.Paid,

//                    // Active bank account of the tutor for this course
//                    // (exact tutor row first, same-user fallback next)
//                    TutorAccount = activeTutorAccounts
//                        .Where(a =>
//                            a.TutorId == f.TutorId ||
//                            (tutorUserMap.ContainsKey(f.TutorId) &&
//                             tutorUserMap[f.TutorId] != null &&
//                             a.UserId == tutorUserMap[f.TutorId]))
//                        .OrderByDescending(a =>
//                            a.TutorId == f.TutorId)
//                        .Select(a => new
//                        {
//                            a.AccountId,
//                            a.BankName,
//                            a.AccountHolderName,
//                            a.AccountNumber,
//                            a.AccountType
//                        })
//                        .FirstOrDefault(),

//                    // All payment submissions for this fee
//                    // (Pending / Accepted / Rejected + screenshot + reason)
//                    Payments = db.Payments
//                        .Where(p => p.FeeId == f.FeeId)
//                        .OrderByDescending(p => p.PaymentDate)
//                        .Select(p => new
//                        {
//                            p.PaymentId,
//                            p.Amount,
//                            p.PaymentType,
//                            p.PaymentDate,
//                            p.PaymentStatus,
//                            p.TutorStatus,
//                            p.ParentStatus,
//                            p.PaymentProofPath,
//                            p.TransactionReference,
//                            p.RejectionReason,
//                            p.ReviewedAt
//                        })
//                        .ToList()
//                }).ToList();


//                // =====================================================
//                // 5. STUDENT TOTALS
//                // =====================================================

//                decimal totalFee = courseFees.Sum(x => x.TotalFee);

//                decimal totalPaid = courseFees.Sum(x => x.Paid);

//                decimal totalRemaining = courseFees.Sum(x => x.Remaining);


//                // =====================================================
//                // 6. RETURN STUDENT FEE
//                // =====================================================

//                return Ok(new
//                {
//                    StudentId = student.StudentId,

//                    StudentName = student.User != null
//                        ? student.User.FullName
//                        : "Unknown",

//                    FeeResponsibility = student.FeeResponsibility,

//                    TotalFee = totalFee,

//                    TotalPaid = totalPaid,

//                    TotalRemaining = totalRemaining,

//                    Courses = courseFees
//                });
//            }
//            catch (Exception ex)
//            {
//                return StatusCode(500, new
//                {
//                    message = "An error occurred while getting student fee.",
//                    error = ex.Message
//                });
//            }
//        }

//        [Authorize]
//        [HttpPut("edit-profile")]
//        public async Task<IActionResult> EditStudentProfile([FromBody] EditStudentProfileDTO dto)
//        {
//            try
//            {
//                // =========================================
//                // 1. GET LOGGED-IN USER ID FROM JWT
//                // =========================================

//                var userIdClaim = User.FindFirst(ClaimTypes.NameIdentifier);

//                if (userIdClaim == null)
//                {
//                    return Unauthorized(new
//                    {
//                        message = "Invalid token"
//                    });
//                }

//                int userId = int.Parse(userIdClaim.Value);

//                // =========================================
//                // 2. VALIDATE DTO
//                // =========================================

//                if (dto == null)
//                {
//                    return BadRequest(new
//                    {
//                        message = "Invalid request data"
//                    });
//                }

//                if (string.IsNullOrWhiteSpace(dto.FullName))
//                {
//                    return BadRequest(new
//                    {
//                        message = "Full name is required"
//                    });
//                }

//                if (string.IsNullOrWhiteSpace(dto.Phone))
//                {
//                    return BadRequest(new
//                    {
//                        message = "Phone number is required"
//                    });
//                }

//                // =========================================
//                // 3. FIND STUDENT
//                // =========================================

//                var student = await db.Students
//                    .Include(s => s.User)
//                    .FirstOrDefaultAsync(s => s.UserId == userId);

//                if (student == null)
//                {
//                    return NotFound(new
//                    {
//                        message = "Student not found"
//                    });
//                }

//                // =========================================
//                // 4. CHECK CNIC DUPLICATE
//                // =========================================

//                if (!string.IsNullOrWhiteSpace(dto.Cnic))
//                {
//                    bool cnicExists = await db.Users.AnyAsync(u =>
//                        u.Cnic == dto.Cnic && u.UserId != userId);

//                    if (cnicExists)
//                    {
//                        return BadRequest(new
//                        {
//                            message = "This CNIC is already registered"
//                        });
//                    }
//                }

//                // =========================================
//                // 5. UPDATE USER TABLE
//                // =========================================

//                student.User.FullName = dto.FullName.Trim();
//                student.User.Phone = dto.Phone.Trim();

//                if (!string.IsNullOrWhiteSpace(dto.Cnic))
//                {
//                    student.User.Cnic = dto.Cnic.Trim();
//                }

//                // =========================================
//                // 6. UPDATE STUDENT TABLE
//                // =========================================

//                student.Location = dto.Location;

//                student.Latitude = dto.Latitude;
//                student.Longitude = dto.Longitude;

//                // =========================================
//                // 7. SAVE CHANGES
//                // =========================================

//                await db.SaveChangesAsync();

//                // =========================================
//                // 8. RETURN UPDATED PROFILE
//                // =========================================

//                return Ok(new
//                {
//                    message = "Profile updated successfully",

//                    student_id = student.StudentId,
//                    full_name = student.User.FullName,
//                    email = student.User.Email,
//                    cnic = student.User.Cnic,
//                    phone = student.User.Phone,
//                    location = student.Location,
//                    latitude = student.Latitude,
//                    longitude = student.Longitude
//                });
//            }
//            catch (Exception ex)
//            {
//                Console.WriteLine("EDIT STUDENT PROFILE ERROR: " + ex.Message);

//                return StatusCode(500, new
//                {
//                    message = "Internal server error",
//                    error = ex.Message
//                });
//            }
//        }



//        // =========================================================
//        // STUDENT SEND PAYMENT
//        // Only students with FeeResponsibility = ByMe
//        //
//        // The SAME existing route accepts TWO content types:
//        //   1. application/json   -> legacy { feeId, amount }
//        //   2. multipart/form-data -> feeId + amount + screenshot
//        //      (+ optional transactionReference)
//        //
//        // Rules enforced:
//        //   - amount > 0
//        //   - amount <= outstanding (ACCEPTED payments only)
//        //   - no duplicate submission while a payment is pending
//        //   - initial payment_status = 'Pending'
//        //     (Pending Tutor Verification)
//        // =========================================================

//        // =====================================================
//        // PING - tiny anonymous connectivity check.
//        // The app calls GET /api/Student/ping when a payment
//        // upload fails with "Network Error" to tell apart
//        // "backend not reachable" from "upload failed".
//        // Open http://<pc-ip>:5000/api/Student/ping in the
//        // phone browser to test the network independently.
//        // =====================================================
//        [AllowAnonymous]
//        [HttpGet("ping")]
//        public IActionResult Ping()
//        {
//            return Ok(new
//            {
//                message = "pong",
//                serverTime = DateTime.Now,
//                machine = Environment.MachineName
//            });
//        }


//        [Authorize]
//        [HttpPost("student-send-payment")]
//        public async Task<IActionResult> SendStudentPayment()
//        {
//            try
//            {
//                // NOTE: MVC cannot bind an HttpRequest action
//                // parameter - HttpRequest is abstract, so
//                // ComplexObjectModelBinder fails with
//                // "Could not create an instance of type
//                // Microsoft.AspNetCore.Http.HttpRequest".
//                // Take the request from the current context.
//                var request = HttpContext.Request;

//                // =====================================================
//                // 1. PARSE REQUEST (JSON or multipart/form-data)
//                // =====================================================

//                int feeId = 0;
//                decimal amount = 0;
//                string? transactionReference = null;
//                IFormFile? screenshot = null;

//                if (request.HasFormContentType)
//                {
//                    var form = await request.ReadFormAsync();

//                    int.TryParse(
//                        form["feeId"].FirstOrDefault(),
//                        out feeId);

//                    decimal.TryParse(
//                        form["amount"].FirstOrDefault(),
//                        System.Globalization.NumberStyles.Number,
//                        System.Globalization.CultureInfo.InvariantCulture,
//                        out amount);

//                    transactionReference =
//                        form["transactionReference"].FirstOrDefault();

//                    screenshot =
//                        form.Files.GetFile("screenshot") ??
//                        form.Files.FirstOrDefault();
//                }
//                else
//                {
//                    PaymentRequestDto? model;

//                    try
//                    {
//                        model = await request.ReadFromJsonAsync<PaymentRequestDto>();
//                    }
//                    catch (System.Text.Json.JsonException)
//                    {
//                        model = null;
//                    }

//                    if (model == null)
//                        return BadRequest(new
//                        {
//                            message = "Request body is required."
//                        });

//                    feeId = model.FeeId;
//                    amount = model.Amount;
//                }


//                // =====================================================
//                // 2. JWT -> LOGGED-IN USER -> STUDENT (ByMe)
//                // =====================================================

//                var userIdClaim =
//                    User.FindFirst(ClaimTypes.NameIdentifier)?.Value;

//                if (string.IsNullOrEmpty(userIdClaim))
//                {
//                    return Unauthorized("User ID not found.");
//                }

//                int userId = int.Parse(userIdClaim);

//                var student = db.Students
//                    .FirstOrDefault(s =>
//                        s.UserId == userId &&
//                        s.FeeResponsibility == "ByMe");

//                if (student == null)
//                {
//                    return Unauthorized(
//                        "Student not found or Fee Responsibility is not ByMe."
//                    );
//                }


//                // =====================================================
//                // 3. AUTHORIZATION: fee must belong to this student
//                // =====================================================

//                var fee = db.StudentCourseFees
//                    .FirstOrDefault(x =>
//                        x.FeeId == feeId &&
//                        x.StudentId == student.StudentId);

//                if (fee == null)
//                {
//                    return NotFound("Fee not found for this student.");
//                }


//                // =====================================================
//                // 4. VALIDATE AMOUNT (> 0)
//                // =====================================================

//                if (amount <= 0)
//                {
//                    return BadRequest("Invalid Amount.");
//                }


//                // =====================================================
//                // 5. OUTSTANDING = total fee - ACCEPTED payments only
//                //    (rejected / pending payments do not reduce it)
//                // =====================================================

//                var received = db.Payments
//                    .Where(x =>
//                        x.FeeId == feeId &&
//                        (x.PaymentStatus == "Accepted" ||
//                         x.TutorStatus == "Received"))
//                    .Sum(x => (decimal?)x.Amount) ?? 0;

//                var remaining = fee.TotalFee - received;

//                if (amount > remaining)
//                {
//                    return BadRequest(
//                        "Amount exceeds remaining balance."
//                    );
//                }


//                // =====================================================
//                // 6. DUPLICATE PREVENTION
//                //    Only one submission may await verification per fee.
//                //    (Rejected payments never block a resubmission.)
//                // =====================================================

//                if (db.Payments.Any(x =>
//                        x.FeeId == feeId &&
//                        x.PaymentStatus == "Pending" &&
//                        x.TutorStatus == "Pending"))
//                {
//                    return Conflict(new
//                    {
//                        message = "A payment for this course is already awaiting tutor verification. Please wait until the tutor accepts or rejects it."
//                    });
//                }


//                // =====================================================
//                // 7. SCREENSHOT PROOF (required on the new
//                //    multipart flow; legacy JSON stays compatible)
//                // =====================================================

//                string? proofPath = null;

//                if (request.HasFormContentType)
//                {
//                    if (screenshot == null || screenshot.Length == 0)
//                    {
//                        return BadRequest(
//                            "Payment screenshot is required."
//                        );
//                    }

//                    proofPath = await SavePaymentProofAsync(
//                        screenshot, feeId, userId);

//                    if (proofPath == null)
//                    {
//                        return BadRequest(
//                            "Invalid screenshot. Allowed types: .jpg, .jpeg, .png, .webp."
//                        );
//                    }
//                }


//                // =====================================================
//                // 8. SNAPSHOT OF TUTOR'S BANK ACCOUNT
//                //    (so history shows where the money was sent even
//                //     if the tutor changes accounts later)
//                // =====================================================

//                var tutorAccount = db.TutorPaymentAccounts
//                    .FirstOrDefault(a =>
//                        a.TutorId == fee.TutorId &&
//                        a.IsActive);

//                // Same-user fallback: Tutor.user_id has no UNIQUE
//                // constraint, so the course tutor and the account can
//                // sit on two different Tutor rows of the SAME user.
//                if (tutorAccount == null)
//                {
//                    var feeTutorUserId = await db.Tutors
//                        .AsNoTracking()
//                        .Where(t => t.TutorId == fee.TutorId)
//                        .Select(t => t.UserId)
//                        .FirstOrDefaultAsync();

//                    if (feeTutorUserId != null)
//                    {
//                        tutorAccount = await (
//                            from a in db.TutorPaymentAccounts

//                            join t in db.Tutors
//                                on a.TutorId equals t.TutorId

//                            where a.IsActive &&
//                                  t.UserId == feeTutorUserId

//                            select a
//                        ).FirstOrDefaultAsync();
//                    }
//                }


//                // =====================================================
//                // 9. CREATE PAYMENT - initial status Pending Tutor
//                //    Verification
//                // =====================================================

//                var payment = new Payment
//                {
//                    FeeId = feeId,

//                    Amount = amount,

//                    PaymentType = amount == remaining
//                        ? "Full"
//                        : "Partial",

//                    PaymentDate = DateTime.Now,

//                    // Student sent the payment proof
//                    ParentStatus = "Sent",

//                    // Tutor has not verified it yet
//                    TutorStatus = "Pending",

//                    // Pending Tutor Verification
//                    PaymentStatus = "Pending",

//                    SubmittedByUserId = userId,

//                    TransactionReference =
//                        string.IsNullOrWhiteSpace(transactionReference)
//                            ? null
//                            : transactionReference.Trim(),

//                    PaymentProofPath = proofPath,

//                    AccountId = tutorAccount?.AccountId,

//                    PaidToBankName = tutorAccount?.BankName,

//                    PaidToAccountHolder =
//                        tutorAccount?.AccountHolderName,

//                    PaidToAccountNumber =
//                        tutorAccount?.AccountNumber
//                };


//                // =====================================================
//                // 10. SAVE INSIDE A TRANSACTION
//                // =====================================================

//                await using (var transaction =
//                    await db.Database.BeginTransactionAsync())
//                {
//                    db.Payments.Add(payment);

//                    await db.SaveChangesAsync();

//                    await transaction.CommitAsync();
//                }


//                // =====================================================
//                // 11. IN-APP NOTIFICATION: tutor is notified that a
//                //     payment submission is awaiting verification
//                // =====================================================

//                await _notificationService
//                    .TryNotifyPaymentRecordedAsync(payment.PaymentId);


//                // =====================================================
//                // 12. SUCCESS RESPONSE
//                // =====================================================

//                return Ok(new
//                {
//                    Message = "Payment submitted for tutor verification.",

//                    PaymentId = payment.PaymentId,

//                    FeeId = feeId,

//                    Amount = amount,

//                    PaymentType = payment.PaymentType,

//                    PaymentStatus = payment.PaymentStatus,

//                    RemainingAfterPayment = remaining - amount
//                });
//            }
//            catch (Exception ex)
//            {
//                return StatusCode(500, new
//                {
//                    message = "An error occurred while sending payment.",
//                    error = ex.Message
//                });
//            }
//        }


//        // =========================================================
//        // SAVE PAYMENT SCREENSHOT PROOF (wwwroot/PaymentProofs)
//        // Served as a static file: {origin}/PaymentProofs/xxx.jpg
//        // =========================================================
//        private async Task<string?> SavePaymentProofAsync(
//            IFormFile file,
//            int feeId,
//            int userId)
//        {
//            if (file == null || file.Length == 0)
//            {
//                return null;
//            }

//            var allowedExtensions =
//                new HashSet<string>(
//                    StringComparer.OrdinalIgnoreCase)
//                {
//                    ".jpg",
//                    ".jpeg",
//                    ".png",
//                    ".webp"
//                };

//            string extension =
//                Path.GetExtension(file.FileName ?? string.Empty);

//            // Some devices only send a MIME type - map it back.
//            if (string.IsNullOrWhiteSpace(extension) &&
//                !string.IsNullOrWhiteSpace(file.ContentType))
//            {
//                extension = file.ContentType switch
//                {
//                    "image/jpeg" => ".jpg",
//                    "image/png" => ".png",
//                    "image/webp" => ".webp",
//                    _ => string.Empty
//                };
//            }

//            if (string.IsNullOrWhiteSpace(extension) ||
//                !allowedExtensions.Contains(extension))
//            {
//                return null;
//            }

//            string webRootPath = _environment.WebRootPath;

//            if (string.IsNullOrWhiteSpace(webRootPath))
//            {
//                webRootPath =
//                    Path.Combine(
//                        Directory.GetCurrentDirectory(),
//                        "wwwroot"
//                    );
//            }

//            string folder =
//                Path.Combine(webRootPath, "PaymentProofs");

//            if (!Directory.Exists(folder))
//            {
//                Directory.CreateDirectory(folder);
//            }

//            string uniqueFileName =
//                $"Payment_Fee_{feeId}" +
//                $"_User_{userId}" +
//                $"_{DateTime.UtcNow:yyyyMMddHHmmssfff}" +
//                extension.ToLowerInvariant();

//            string fullFilePath =
//                Path.Combine(folder, uniqueFileName);

//            await using (
//                var stream = new FileStream(
//                    fullFilePath,
//                    FileMode.Create,
//                    FileAccess.Write,
//                    FileShare.None)
//            )
//            {
//                await file.CopyToAsync(stream);
//            }

//            return "/PaymentProofs/" + uniqueFileName;
//        }


//        // =========================================================
//        // STUDENT PAYMENT HISTORY + VERIFICATION STATUS
//        // =========================================================
//        [Authorize]
//        [HttpGet("student-payment-history")]
//        public IActionResult GetStudentPaymentHistory()
//        {
//            try
//            {
//                // =====================================================
//                // 1. JWT -> STUDENT (ByMe)
//                // =====================================================

//                var userIdClaim =
//                    User.FindFirst(ClaimTypes.NameIdentifier)?.Value;

//                if (string.IsNullOrEmpty(userIdClaim))
//                {
//                    return Unauthorized("User ID not found.");
//                }

//                int userId = int.Parse(userIdClaim);

//                var student = db.Students
//                    .FirstOrDefault(s =>
//                        s.UserId == userId &&
//                        s.FeeResponsibility == "ByMe");

//                if (student == null)
//                {
//                    return Unauthorized(
//                        "Student not found or Fee Responsibility is not ByMe."
//                    );
//                }


//                // =====================================================
//                // 2. ALL PAYMENTS OF THIS STUDENT'S FEES
//                // =====================================================

//                var payments = (
//                    from payment in db.Payments

//                    join fee in db.StudentCourseFees
//                        on payment.FeeId equals fee.FeeId

//                    join course in db.Courses
//                        on fee.CourseId equals course.CourseId

//                    join tutor in db.Tutors
//                        on fee.TutorId equals tutor.TutorId

//                    join tutorUser in db.Users
//                        on tutor.UserId equals tutorUser.UserId

//                    where fee.StudentId == student.StudentId

//                    orderby payment.PaymentDate descending

//                    select new
//                    {
//                        payment.PaymentId,
//                        payment.FeeId,
//                        Course = course.CourseTitle,
//                        Tutor = tutorUser.FullName,
//                        payment.Amount,
//                        payment.PaymentType,
//                        payment.PaymentDate,
//                        payment.PaymentStatus,
//                        payment.TutorStatus,
//                        payment.ParentStatus,
//                        payment.PaymentProofPath,
//                        payment.TransactionReference,
//                        payment.RejectionReason,
//                        payment.ReviewedAt
//                    }
//                ).ToList();


//                // =====================================================
//                // 3. TOTALS (accepted payments only)
//                // =====================================================

//                var feeIds = db.StudentCourseFees
//                    .Where(f => f.StudentId == student.StudentId)
//                    .Select(f => f.FeeId)
//                    .ToList();

//                decimal totalFee = db.StudentCourseFees
//                    .Where(f => f.StudentId == student.StudentId)
//                    .Sum(f => (decimal?)f.TotalFee) ?? 0;

//                decimal totalPaid = db.Payments
//                    .Where(p =>
//                        p.FeeId != null &&
//                        feeIds.Contains(p.FeeId.Value) &&
//                        (p.PaymentStatus == "Accepted" ||
//                         p.TutorStatus == "Received"))
//                    .Sum(p => (decimal?)p.Amount) ?? 0;


//                return Ok(new
//                {
//                    payments,
//                    totalFee,
//                    totalPaid,
//                    totalRemaining = totalFee - totalPaid
//                });
//            }
//            catch (Exception ex)
//            {
//                return StatusCode(500, new
//                {
//                    message = "An error occurred while loading payment history.",
//                    error = ex.Message
//                });
//            }
//        }

//        // ============================================================
//        // SEARCH ALL STUDENTS / SEARCH STUDENTS BY NAME
//        // ============================================================
//        [Authorize]
//        [HttpGet("search-students")]
//        public async Task<IActionResult> SearchStudents([FromQuery(Name = "name")] string? name = "")
//        {
//            try
//            {
//                // ============================================================
//                // STEP 1: VERIFY LOGGED-IN USER
//                // ============================================================

//                var userIdClaim =
//                    User.FindFirst(ClaimTypes.NameIdentifier)?.Value;

//                if (string.IsNullOrWhiteSpace(userIdClaim))
//                {
//                    return Unauthorized(new
//                    {
//                        message = "User is not authenticated."
//                    });
//                }

//                if (!int.TryParse(userIdClaim, out int userId))
//                {
//                    return Unauthorized(new
//                    {
//                        message = "Invalid user ID."
//                    });
//                }

//                // ============================================================
//                // STEP 2: GET LOGGED-IN STUDENT
//                // ============================================================

//                var student = await db.Students
//                    .FirstOrDefaultAsync(s => s.UserId == userId);

//                if (student == null)
//                {
//                    return NotFound(new
//                    {
//                        message = "Student profile not found."
//                    });
//                }

//                // ============================================================
//                // STEP 3: CLEAN SEARCH NAME
//                // ============================================================

//                name = (name ?? string.Empty).Trim();

//                // ============================================================
//                // STEP 4: GET OTHER STUDENTS
//                // ============================================================

//                var studentsQuery =
//                    from s in db.Students
//                    join u in db.Users
//                        on s.UserId equals u.UserId
//                    where
//                        s.StudentId != student.StudentId &&
//                        u.Role == "Student"
//                    select new
//                    {
//                        studentId = s.StudentId,
//                        userId = u.UserId,
//                        fullName = u.FullName,
//                        email = u.Email
//                    };

//                // ============================================================
//                // STEP 5: APPLY SEARCH ONLY WHEN NAME IS PROVIDED
//                // ============================================================

//                if (!string.IsNullOrWhiteSpace(name))
//                {
//                    studentsQuery = studentsQuery.Where(x =>
//                        x.fullName != null &&
//                        x.fullName.Contains(name));
//                }

//                // ============================================================
//                // STEP 6: GET STUDENTS
//                // ============================================================

//                var students = await studentsQuery
//                    .OrderBy(x => x.fullName)
//                    .ToListAsync();

//                // ============================================================
//                // STEP 7: GET FRIENDSHIP RECORDS
//                // ============================================================

//                var friendshipRecords = await db.StudentFriends
//                    .Where(f =>
//                        f.StudentId == student.StudentId ||
//                        f.FriendStudentId == student.StudentId)
//                    .ToListAsync();

//                // ============================================================
//                // STEP 8: ADD FRIENDSHIP STATUS
//                // ============================================================

//                var result = students.Select(s =>
//                {
//                    // --------------------------------------------------------
//                    // Find relationship between current student and target
//                    // --------------------------------------------------------

//                    var friendship = friendshipRecords
//                        .Where(f =>
//                            (
//                                f.StudentId == student.StudentId &&
//                                f.FriendStudentId == s.studentId
//                            )
//                            ||
//                            (
//                                f.StudentId == s.studentId &&
//                                f.FriendStudentId == student.StudentId
//                            )
//                        )
//                        .OrderByDescending(f => f.FriendshipId)
//                        .FirstOrDefault();

//                    // --------------------------------------------------------
//                    // Default values
//                    // --------------------------------------------------------

//                    string relationshipStatus = "None";

//                    bool friendRequestSent = false;

//                    bool friendRequestReceived = false;

//                    // --------------------------------------------------------
//                    // Check friendship
//                    // --------------------------------------------------------

//                    if (friendship != null)
//                    {
//                        // ----------------------------------------------------
//                        // ACCEPTED
//                        // ----------------------------------------------------

//                        if (friendship.Status == "Accepted")
//                        {
//                            relationshipStatus = "Accepted";
//                        }

//                        // ----------------------------------------------------
//                        // PENDING
//                        // ----------------------------------------------------

//                        else if (friendship.Status == "Pending")
//                        {
//                            // Current student sent request
//                            if (friendship.StudentId == student.StudentId)
//                            {
//                                relationshipStatus = "PendingSent";
//                                friendRequestSent = true;
//                            }

//                            // Other student sent request
//                            else
//                            {
//                                relationshipStatus = "PendingReceived";
//                                friendRequestReceived = true;
//                            }
//                        }

//                        // ----------------------------------------------------
//                        // REJECTED
//                        // ----------------------------------------------------

//                        else if (friendship.Status == "Rejected")
//                        {
//                            relationshipStatus = "Rejected";
//                        }

//                        // ----------------------------------------------------
//                        // BLOCKED
//                        // ----------------------------------------------------

//                        else if (friendship.Status == "Blocked")
//                        {
//                            relationshipStatus = "Blocked";
//                        }
//                    }

//                    // --------------------------------------------------------
//                    // Return student
//                    // --------------------------------------------------------

//                    return new
//                    {
//                        studentId = s.studentId,
//                        userId = s.userId,
//                        fullName = s.fullName,
//                        email = s.email,

//                        relationshipStatus = relationshipStatus,

//                        friendRequestSent = friendRequestSent,

//                        friendRequestReceived = friendRequestReceived
//                    };
//                }).ToList();

//                // ============================================================
//                // STEP 9: RETURN RESPONSE
//                // ============================================================

//                return Ok(new
//                {
//                    search = name,
//                    totalStudents = result.Count,
//                    students = result
//                });
//            }
//            catch (Exception ex)
//            {
//                // ============================================================
//                // ERROR
//                // ============================================================

//                return StatusCode(500, new
//                {
//                    message = "An error occurred while searching students.",
//                    error = ex.Message
//                });
//            }
//        }

//        // ============================================================
//        // ADD FRIEND
//        // ============================================================
//        [Authorize]
//        [HttpPost("add-friend")]
//        public async Task<IActionResult> AddFriend([FromBody] AddFriendRequest? model)
//        {
//            try
//            {
//                // ============================================================
//                // STEP 1: VERIFY LOGGED-IN USER
//                // ============================================================

//                var userIdClaim =
//                    User.FindFirst(ClaimTypes.NameIdentifier)?.Value;

//                if (string.IsNullOrWhiteSpace(userIdClaim))
//                {
//                    return Unauthorized(new
//                    {
//                        message = "User is not authenticated."
//                    });
//                }

//                if (!int.TryParse(userIdClaim, out int userId))
//                {
//                    return Unauthorized(new
//                    {
//                        message = "Invalid user ID."
//                    });
//                }

//                // ============================================================
//                // STEP 2: GET CURRENT STUDENT
//                // ============================================================

//                var student = await db.Students
//                    .FirstOrDefaultAsync(s => s.UserId == userId);

//                if (student == null)
//                {
//                    return NotFound(new
//                    {
//                        message = "Student profile not found."
//                    });
//                }

//                // ============================================================
//                // STEP 3: VALIDATE REQUEST
//                // ============================================================

//                if (model == null || model.FriendStudentId <= 0)
//                {
//                    return BadRequest(new
//                    {
//                        message = "Please provide a valid friend student ID."
//                    });
//                }

//                // ============================================================
//                // STEP 4: PREVENT ADDING YOURSELF
//                // ============================================================

//                if (student.StudentId == model.FriendStudentId)
//                {
//                    return BadRequest(new
//                    {
//                        message = "You cannot add yourself as a friend."
//                    });
//                }

//                // ============================================================
//                // STEP 5: FIND TARGET STUDENT
//                // ============================================================

//                var friendStudent = await (
//                    from s in db.Students
//                    join u in db.Users
//                        on s.UserId equals u.UserId

//                    where
//                        s.StudentId == model.FriendStudentId &&
//                        u.Role == "Student"

//                    select new
//                    {
//                        studentId = s.StudentId,
//                        userId = u.UserId,
//                        fullName = u.FullName
//                    }
//                ).FirstOrDefaultAsync();

//                if (friendStudent == null)
//                {
//                    return NotFound(new
//                    {
//                        message = "Student not found."
//                    });
//                }

//                // ============================================================
//                // STEP 6: CHECK EXISTING FRIENDSHIP
//                // ============================================================

//                var existingFriendship = await db.StudentFriends
//                    .Where(f =>
//                        (
//                            f.StudentId == student.StudentId &&
//                            f.FriendStudentId == model.FriendStudentId
//                        )
//                        ||
//                        (
//                            f.StudentId == model.FriendStudentId &&
//                            f.FriendStudentId == student.StudentId
//                        )
//                    )
//                    .OrderByDescending(f => f.FriendshipId)
//                    .FirstOrDefaultAsync();

//                // ============================================================
//                // STEP 7: HANDLE EXISTING FRIENDSHIP
//                // ============================================================

//                if (existingFriendship != null)
//                {
//                    // --------------------------------------------------------
//                    // ALREADY FRIENDS
//                    // --------------------------------------------------------

//                    if (existingFriendship.Status == "Accepted")
//                    {
//                        return BadRequest(new
//                        {
//                            message =
//                                "You are already friends with this student.",

//                            status = "Accepted"
//                        });
//                    }

//                    // --------------------------------------------------------
//                    // PENDING
//                    // --------------------------------------------------------

//                    if (existingFriendship.Status == "Pending")
//                    {
//                        // Current student already sent request
//                        if (existingFriendship.StudentId ==
//                            student.StudentId)
//                        {
//                            return BadRequest(new
//                            {
//                                message =
//                                    "Friend request already sent.",

//                                status = "PendingSent",

//                                friendshipId =
//                                    existingFriendship.FriendshipId
//                            });
//                        }

//                        // Other student sent request
//                        return BadRequest(new
//                        {
//                            message =
//                                "This student has already sent you a friend request. Please accept or reject it.",

//                            status = "PendingReceived",

//                            friendshipId =
//                                existingFriendship.FriendshipId
//                        });
//                    }

//                    // --------------------------------------------------------
//                    // BLOCKED
//                    // --------------------------------------------------------

//                    if (existingFriendship.Status == "Blocked")
//                    {
//                        return BadRequest(new
//                        {
//                            message =
//                                "This friendship is blocked.",

//                            status = "Blocked"
//                        });
//                    }

//                    // --------------------------------------------------------
//                    // REJECTED
//                    // --------------------------------------------------------
//                    //
//                    // Allow sending a new request.
//                    // --------------------------------------------------------

//                    if (existingFriendship.Status == "Rejected")
//                    {
//                        existingFriendship.StudentId =
//                            student.StudentId;

//                        existingFriendship.FriendStudentId =
//                            model.FriendStudentId;

//                        existingFriendship.Status =
//                            "Pending";

//                        existingFriendship.RequestedDate =
//                            DateTime.Now;

//                        existingFriendship.AcceptedDate =
//                            null;

//                        await db.SaveChangesAsync();

//                        return Ok(new
//                        {
//                            message =
//                                "Friend request sent successfully.",

//                            friendshipId =
//                                existingFriendship.FriendshipId,

//                            status = "Pending",

//                            friendStudentId =
//                                friendStudent.studentId,

//                            friendName =
//                                friendStudent.fullName
//                        });
//                    }
//                }

//                // ============================================================
//                // STEP 8: CREATE NEW FRIEND REQUEST
//                // ============================================================

//                var friendship = new StudentFriend
//                {
//                    StudentId =
//                        student.StudentId,

//                    FriendStudentId =
//                        model.FriendStudentId,

//                    Status =
//                        "Pending",

//                    RequestedDate =
//                        DateTime.Now
//                };

//                db.StudentFriends.Add(friendship);

//                await db.SaveChangesAsync();

//                // ============================================================
//                // STEP 9: RETURN SUCCESS
//                // ============================================================

//                return Ok(new
//                {
//                    message =
//                        "Friend request sent successfully.",

//                    friendshipId =
//                        friendship.FriendshipId,

//                    status =
//                        friendship.Status,

//                    friendStudentId =
//                        friendStudent.studentId,

//                    friendName =
//                        friendStudent.fullName
//                });
//            }
//            catch (Exception ex)
//            {
//                return StatusCode(500, new
//                {
//                    message =
//                        "An error occurred while adding friend.",

//                    error =
//                        ex.Message
//                });
//            }
//        }

//        [Authorize]
//        [HttpGet("friend-requests")]
//        public async Task<IActionResult> GetFriendRequests()
//        {
//            try
//            {
//                // ============================================================
//                // STEP 1: VERIFY LOGGED-IN USER
//                // ============================================================

//                var userIdClaim = User.FindFirst(ClaimTypes.NameIdentifier)?.Value;

//                if (string.IsNullOrEmpty(userIdClaim))
//                {
//                    return Unauthorized(new
//                    {
//                        message = "User is not authenticated."
//                    });
//                }

//                if (!int.TryParse(userIdClaim, out int userId))
//                {
//                    return Unauthorized(new
//                    {
//                        message = "Invalid user ID."
//                    });
//                }

//                // ============================================================
//                // STEP 2: GET LOGGED-IN STUDENT
//                // ============================================================

//                var student = await db.Students
//                    .FirstOrDefaultAsync(s => s.UserId == userId);

//                if (student == null)
//                {
//                    return NotFound(new
//                    {
//                        message = "Student profile not found."
//                    });
//                }

//                // ============================================================
//                // STEP 3: GET PENDING FRIEND REQUESTS
//                // ============================================================
//                //
//                // friendStudentId = logged-in student
//                //
//                // studentId = student who sent the request
//                //
//                // Example:
//                //
//                // Ahmed -> Maryam
//                //
//                // student_id       = Ahmed
//                // friend_student_id = Maryam
//                //
//                // If Maryam is logged in, this request will be returned.
//                // ============================================================

//                var requests = await (
//                    from f in db.StudentFriends

//                    join sender in db.Students
//                        on f.StudentId equals sender.StudentId

//                    join senderUser in db.Users
//                        on sender.UserId equals senderUser.UserId

//                    where f.FriendStudentId == student.StudentId
//                          && f.Status == "Pending"

//                    orderby f.RequestedDate descending

//                    select new
//                    {
//                        friendshipId = f.FriendshipId,

//                        senderStudentId = sender.StudentId,

//                        senderUserId = senderUser.UserId,

//                        senderName = senderUser.FullName,

//                        senderEmail = senderUser.Email,

//                        status = f.Status,

//                        requestedDate = f.RequestedDate
//                    }
//                ).ToListAsync();

//                // ============================================================
//                // STEP 4: RETURN RESPONSE
//                // ============================================================

//                return Ok(new
//                {
//                    totalRequests = requests.Count,
//                    requests = requests
//                });
//            }
//            catch (Exception ex)
//            {
//                return StatusCode(500, new
//                {
//                    message = "An error occurred while getting friend requests.",
//                    error = ex.Message
//                });
//            }
//        }

//        [Authorize]
//        [HttpPost("accept-friend-request")]
//        public async Task<IActionResult> AcceptFriendRequest([FromBody] FriendRequestActionRequest model)
//        {
//            try
//            {
//                // ============================================================
//                // STEP 1: VERIFY LOGGED-IN USER
//                // ============================================================

//                var userIdClaim = User.FindFirst(ClaimTypes.NameIdentifier)?.Value;

//                if (string.IsNullOrEmpty(userIdClaim))
//                {
//                    return Unauthorized(new
//                    {
//                        message = "User is not authenticated."
//                    });
//                }

//                if (!int.TryParse(userIdClaim, out int userId))
//                {
//                    return Unauthorized(new
//                    {
//                        message = "Invalid user ID."
//                    });
//                }

//                // ============================================================
//                // STEP 2: GET LOGGED-IN STUDENT
//                // ============================================================

//                var student = await db.Students
//                    .FirstOrDefaultAsync(s => s.UserId == userId);

//                if (student == null)
//                {
//                    return NotFound(new
//                    {
//                        message = "Student profile not found."
//                    });
//                }

//                // ============================================================
//                // STEP 3: VALIDATE REQUEST
//                // ============================================================

//                if (model == null || model.FriendshipId <= 0)
//                {
//                    return BadRequest(new
//                    {
//                        message = "Please provide a valid friendship ID."
//                    });
//                }

//                // ============================================================
//                // STEP 4: FIND FRIEND REQUEST
//                // ============================================================
//                //
//                // IMPORTANT:
//                //
//                // friend_student_id MUST be the logged-in student.
//                //
//                // This prevents Student A from accepting Student B's
//                // friend request that was actually sent to Student C.
//                // ============================================================

//                var friendship = await db.StudentFriends
//                    .FirstOrDefaultAsync(f =>
//                        f.FriendshipId == model.FriendshipId &&
//                        f.FriendStudentId == student.StudentId &&
//                        f.Status == "Pending"
//                    );

//                if (friendship == null)
//                {
//                    return NotFound(new
//                    {
//                        message = "Pending friend request not found."
//                    });
//                }

//                // ============================================================
//                // STEP 5: ACCEPT REQUEST
//                // ============================================================

//                friendship.Status = "Accepted";
//                friendship.AcceptedDate = DateTime.Now;

//                await db.SaveChangesAsync();

//                // ============================================================
//                // STEP 6: GET FRIEND NAME
//                // ============================================================

//                var senderStudent = await (
//                    from s in db.Students
//                    join u in db.Users
//                        on s.UserId equals u.UserId
//                    where s.StudentId == friendship.StudentId
//                    select new
//                    {
//                        studentId = s.StudentId,
//                        fullName = u.FullName
//                    }
//                ).FirstOrDefaultAsync();

//                // ============================================================
//                // STEP 7: RETURN SUCCESS
//                // ============================================================

//                return Ok(new
//                {
//                    message = "Friend request accepted successfully.",
//                    friendshipId = friendship.FriendshipId,
//                    status = friendship.Status,
//                    friendStudentId = friendship.StudentId,
//                    friendName = senderStudent?.fullName
//                });
//            }
//            catch (Exception ex)
//            {
//                return StatusCode(500, new
//                {
//                    message = "An error occurred while accepting friend request.",
//                    error = ex.Message
//                });
//            }
//        }

//        [Authorize]
//        [HttpPost("reject-friend-request")]
//        public async Task<IActionResult> RejectFriendRequest([FromBody] FriendRequestActionRequest model)
//        {
//            try
//            {
//                // ============================================================
//                // STEP 1: VERIFY LOGGED-IN USER
//                // ============================================================

//                var userIdClaim = User.FindFirst(ClaimTypes.NameIdentifier)?.Value;

//                if (string.IsNullOrEmpty(userIdClaim))
//                {
//                    return Unauthorized(new
//                    {
//                        message = "User is not authenticated."
//                    });
//                }

//                if (!int.TryParse(userIdClaim, out int userId))
//                {
//                    return Unauthorized(new
//                    {
//                        message = "Invalid user ID."
//                    });
//                }

//                // ============================================================
//                // STEP 2: GET LOGGED-IN STUDENT
//                // ============================================================

//                var student = await db.Students
//                    .FirstOrDefaultAsync(s => s.UserId == userId);

//                if (student == null)
//                {
//                    return NotFound(new
//                    {
//                        message = "Student profile not found."
//                    });
//                }

//                // ============================================================
//                // STEP 3: VALIDATE REQUEST
//                // ============================================================

//                if (model == null || model.FriendshipId <= 0)
//                {
//                    return BadRequest(new
//                    {
//                        message = "Please provide a valid friendship ID."
//                    });
//                }

//                // ============================================================
//                // STEP 4: FIND PENDING REQUEST
//                // ============================================================

//                var friendship = await db.StudentFriends
//                    .FirstOrDefaultAsync(f =>
//                        f.FriendshipId == model.FriendshipId &&
//                        f.FriendStudentId == student.StudentId &&
//                        f.Status == "Pending"
//                    );

//                if (friendship == null)
//                {
//                    return NotFound(new
//                    {
//                        message = "Pending friend request not found."
//                    });
//                }

//                // ============================================================
//                // STEP 5: REJECT REQUEST
//                // ============================================================

//                friendship.Status = "Rejected";

//                await db.SaveChangesAsync();

//                // ============================================================
//                // STEP 6: RETURN SUCCESS
//                // ============================================================

//                return Ok(new
//                {
//                    message = "Friend request rejected successfully.",
//                    friendshipId = friendship.FriendshipId,
//                    status = friendship.Status
//                });
//            }
//            catch (Exception ex)
//            {
//                return StatusCode(500, new
//                {
//                    message = "An error occurred while rejecting friend request.",
//                    error = ex.Message
//                });
//            }
//        }

//        [Authorize]
//        [HttpGet("all-friends")]
//        public async Task<IActionResult> GetAllFriends()
//        {
//            try
//            {
//                // ============================================================
//                // STEP 1: GET LOGGED-IN USER ID
//                // ============================================================

//                var userIdClaim = User.FindFirst(ClaimTypes.NameIdentifier)?.Value;

//                if (string.IsNullOrEmpty(userIdClaim))
//                {
//                    return Unauthorized(new
//                    {
//                        success = false,
//                        message = "User ID not found in token."
//                    });
//                }

//                if (!int.TryParse(userIdClaim, out int userId))
//                {
//                    return Unauthorized(new
//                    {
//                        success = false,
//                        message = "Invalid User ID."
//                    });
//                }


//                // ============================================================
//                // STEP 2: FIND LOGGED-IN STUDENT
//                // ============================================================

//                var student = await db.Students
//                    .FirstOrDefaultAsync(s => s.UserId == userId);

//                if (student == null)
//                {
//                    return NotFound(new
//                    {
//                        success = false,
//                        message = "Student profile not found."
//                    });
//                }


//                // ============================================================
//                // STEP 3: GET ACCEPTED FRIENDS
//                // ============================================================

//                var friends = await (
//                    from friendship in db.StudentFriends

//                    let friendStudentId =
//                        friendship.StudentId == student.StudentId
//                            ? friendship.FriendStudentId
//                            : friendship.StudentId

//                    join friendStudent in db.Students
//                        on friendStudentId equals friendStudent.StudentId

//                    join friendUser in db.Users
//                        on friendStudent.UserId equals friendUser.UserId

//                    where
//                        friendship.Status == "Accepted"
//                        &&
//                        (
//                            friendship.StudentId == student.StudentId
//                            ||
//                            friendship.FriendStudentId == student.StudentId
//                        )

//                    orderby friendUser.FullName

//                    select new
//                    {
//                        friendshipId = friendship.FriendshipId,

//                        friendStudentId = friendStudent.StudentId,

//                        friendUserId = friendUser.UserId,

//                        friendName = friendUser.FullName,

//                        friendEmail = friendUser.Email,

//                        friendPhone = friendUser.Phone,

//                        friendshipStatus = friendship.Status,

//                        requestedDate = friendship.RequestedDate,

//                        acceptedDate = friendship.AcceptedDate
//                    }
//                ).ToListAsync();


//                // ============================================================
//                // STEP 4: RETURN RESPONSE
//                // ============================================================

//                return Ok(new
//                {
//                    success = true,

//                    message = "Friends retrieved successfully.",

//                    totalFriends = friends.Count,

//                    friends = friends
//                });
//            }
//            catch (Exception ex)
//            {
//                return StatusCode(500, new
//                {
//                    success = false,

//                    message = "An error occurred while getting friends.",

//                    error = ex.Message
//                });
//            }
//        }

//        // GET: /api/Student/non-visiting-group-tutors
//        // Dropdown 1: Tutors this student can create a group with.
//        [HttpGet("non-visiting-group-tutors")]
//        public async Task<IActionResult> GetNonVisitingGroupTutors()
//        {
//            var userIdClaim = User.FindFirst(
//                System.Security.Claims.ClaimTypes.NameIdentifier)?.Value;

//            if (!int.TryParse(userIdClaim, out int userId))
//                return Unauthorized(new { message = "Invalid login." });

//            var student = await db.Students
//                .FirstOrDefaultAsync(s => s.UserId == userId);

//            if (student == null)
//                return NotFound(new { message = "Student not found." });

//            var tutors = await db.Tutors
//                .Where(t =>
//                    t.TeachingMode == "Non-Visiting" &&
//                    (t.Status == "Approved" || t.Status == "Active") &&

//                    // The logged-in student must have an accepted request
//                    // for at least one course with this tutor.
//                    db.Requests.Any(r =>
//                        r.StudentId == student.StudentId &&
//                        r.TutorId == t.TutorId &&
//                        r.Status == "Accepted") &&

//                    // Tutor must have at least one course assigned.
//                    db.TutorCourses.Any(tc =>
//                        tc.TutorId == t.TutorId))
//                .Select(t => new
//                {
//                    tutorId = t.TutorId,
//                    tutorName = db.Users
//                        .Where(u => u.UserId == t.UserId)
//                        .Select(u => u.FullName)
//                        .FirstOrDefault()
//                })
//                .OrderBy(t => t.tutorName)
//                .ToListAsync();

//            return Ok(new
//            {
//                totalTutors = tutors.Count,
//                tutors
//            });
//        }


//        // GET: /api/Student/non-visiting-group-tutor-courses?tutorId=1
//        // Dropdown 2: Courses this student studies with the selected tutor.
//        [HttpGet("non-visiting-group-tutor-courses")]
//        public async Task<IActionResult> GetNonVisitingGroupTutorCourses([FromQuery] int tutorId)
//        {
//            var userIdClaim = User.FindFirst(
//                System.Security.Claims.ClaimTypes.NameIdentifier)?.Value;

//            if (!int.TryParse(userIdClaim, out int userId))
//                return Unauthorized(new { message = "Invalid login." });

//            if (tutorId <= 0)
//                return BadRequest(new { message = "Select a valid tutor." });

//            var student = await db.Students
//                .FirstOrDefaultAsync(s => s.UserId == userId);

//            if (student == null)
//                return NotFound(new { message = "Student not found." });

//            // Make sure the selected tutor is an approved Non-Visiting tutor.
//            bool validTutor = await db.Tutors.AnyAsync(t =>
//                t.TutorId == tutorId &&
//                t.TeachingMode == "Non-Visiting" &&
//                (t.Status == "Approved" || t.Status == "Active"));

//            if (!validTutor)
//            {
//                return BadRequest(new
//                {
//                    message = "The selected tutor is not an approved Non-Visiting tutor."
//                });
//            }

//            // Return only courses that:
//            // 1. The tutor teaches.
//            // 2. The logged-in student has an accepted request for with this tutor.
//            var courses = await db.TutorCourses
//                .Where(tc =>
//                    tc.TutorId == tutorId &&
//                    db.Requests.Any(r =>
//                        r.StudentId == student.StudentId &&
//                        r.TutorId == tutorId &&
//                        r.CourseId == tc.CourseId &&
//                        r.Status == "Accepted"))
//                .Join(
//                    db.Courses,
//                    tc => tc.CourseId,
//                    c => c.CourseId,
//                    (tc, c) => new
//                    {
//                        courseId = c.CourseId,
//                        courseTitle = c.CourseTitle
//                    })
//                .Distinct()
//                .OrderBy(c => c.courseTitle)
//                .ToListAsync();

//            return Ok(new
//            {
//                tutorId,
//                totalCourses = courses.Count,
//                courses
//            });
//        }

//        [HttpPost("create-study-group")]
//        public async Task<IActionResult> CreateStudyGroup([FromBody] CreateStudyGroupDTO model)
//        {
//            var userIdClaim = User.FindFirst(
//                System.Security.Claims.ClaimTypes.NameIdentifier)?.Value;

//            if (!int.TryParse(userIdClaim, out int userId))
//                return Unauthorized(new { message = "Invalid login." });

//            if (model == null || string.IsNullOrWhiteSpace(model.GroupName))
//                return BadRequest(new { message = "Group name is required." });

//            if (model.TutorId <= 0 || model.CourseId <= 0)
//                return BadRequest(new { message = "Select a valid tutor and course." });

//            var student = await db.Students
//                .FirstOrDefaultAsync(s => s.UserId == userId);

//            if (student == null)
//                return NotFound(new { message = "Student not found." });

//            // The tutor must be an approved Non-Visiting tutor.
//            var tutor = await db.Tutors.FirstOrDefaultAsync(t =>
//                t.TutorId == model.TutorId &&
//                t.TeachingMode == "Non-Visiting" &&
//                (t.Status == "Approved" || t.Status == "Active"));

//            if (tutor == null)
//            {
//                return BadRequest(new
//                {
//                    message = "Select an approved Non-Visiting tutor."
//                });
//            }

//            // The selected tutor must teach this course.
//            bool tutorTeachesCourse = await db.TutorCourses.AnyAsync(tc =>
//                tc.TutorId == model.TutorId &&
//                tc.CourseId == model.CourseId);

//            if (!tutorTeachesCourse)
//            {
//                return BadRequest(new
//                {
//                    message = "The selected tutor does not teach this course."
//                });
//            }

//            // The creator must be studying this course with this tutor.
//            bool creatorIsEligible = await db.Requests.AnyAsync(r =>
//                r.StudentId == student.StudentId &&
//                r.TutorId == model.TutorId &&
//                r.CourseId == model.CourseId &&
//                r.Status == "Accepted");

//            if (!creatorIsEligible)
//            {
//                return BadRequest(new
//                {
//                    message = "You must have an accepted request for this course with the selected tutor."
//                });
//            }

//            // One group per creator, tutor and course.
//            bool alreadyCreated = await db.StudyGroups.AnyAsync(g =>
//                g.CreatedByStudentId == student.StudentId &&
//                g.TutorId == model.TutorId &&
//                g.CourseId == model.CourseId &&
//                g.Status != "Cancelled");

//            if (alreadyCreated)
//            {
//                return BadRequest(new
//                {
//                    message = "You have already created a group for this tutor and course."
//                });
//            }

//            await using var transaction =
//                await db.Database.BeginTransactionAsync();

//            try
//            {
//                var group = new StudyGroup
//                {
//                    GroupName = model.GroupName.Trim(),
//                    CreatedByStudentId = student.StudentId,
//                    TutorId = model.TutorId,
//                    CourseId = model.CourseId,
//                    MaxStudents = 10,
//                    Status = "Open",
//                    CreatedDate = DateTime.Now
//                };

//                db.StudyGroups.Add(group);
//                await db.SaveChangesAsync();

//                // Automatically add the creator as member number 1.
//                var member = new StudyGroupMember
//                {
//                    StudyGroupId = group.StudyGroupId,
//                    StudentId = student.StudentId,
//                    JoinedDate = DateTime.Now,
//                    Status = "Active"
//                };

//                db.StudyGroupMembers.Add(member);
//                await db.SaveChangesAsync();

//                await transaction.CommitAsync();

//                return Ok(new
//                {
//                    message = "Non-Visiting tutor study group created successfully.",
//                    studyGroupId = group.StudyGroupId,
//                    groupName = group.GroupName,
//                    tutorId = group.TutorId,
//                    courseId = group.CourseId,
//                    totalMembers = 1,
//                    maxStudents = group.MaxStudents,
//                    remainingSlots = group.MaxStudents - 1,
//                    status = group.Status
//                });
//            }
//            catch
//            {
//                await transaction.RollbackAsync();
//                throw;
//            }
//        }

//        [HttpGet("eligible-group-students")]
//        public async Task<IActionResult> GetEligibleGroupStudents([FromQuery] int tutorId, [FromQuery] int courseId, [FromQuery] int studyGroupId)
//        {
//            var userIdClaim = User.FindFirst(
//                System.Security.Claims.ClaimTypes.NameIdentifier)?.Value;

//            if (!int.TryParse(userIdClaim, out int userId))
//                return Unauthorized(new { message = "Invalid login." });

//            if (tutorId <= 0 || courseId <= 0 || studyGroupId <= 0)
//                return BadRequest(new { message = "Valid IDs are required." });

//            var currentStudent = await db.Students
//                .FirstOrDefaultAsync(s => s.UserId == userId);

//            if (currentStudent == null)
//                return NotFound(new { message = "Student not found." });

//            var group = await db.StudyGroups.FirstOrDefaultAsync(g =>
//                g.StudyGroupId == studyGroupId &&
//                g.TutorId == tutorId &&
//                g.CourseId == courseId);

//            if (group == null)
//                return NotFound(new { message = "Study group not found." });

//            if (group.CreatedByStudentId != currentStudent.StudentId)
//                return StatusCode(403, new
//                {
//                    message = "Only the group creator can view eligible students."
//                });

//            bool validTutor = await db.Tutors.AnyAsync(t =>
//                t.TutorId == group.TutorId &&
//                t.TeachingMode == "Non-Visiting" &&
//                t.Status == "Approved");

//            if (!validTutor)
//                return BadRequest(new
//                {
//                    message = "This group does not have an approved Non-Visiting tutor."
//                });

//            int maxStudents = Math.Min(group.MaxStudents, 10);

//            int membersCount = await db.StudyGroupMembers.CountAsync(m =>
//                m.StudyGroupId == group.StudyGroupId &&
//                m.Status == "Active");

//            int remainingSlots = Math.Max(0, maxStudents - membersCount);

//            if (remainingSlots == 0 || group.Status != "Open")
//            {
//                return Ok(new
//                {
//                    studyGroupId,
//                    tutorId,
//                    courseId,
//                    totalMembers = membersCount,
//                    maxStudents,
//                    remainingSlots = 0,
//                    students = new object[0]
//                });
//            }

//            var eligibleStudents = await db.Students
//                .Where(s =>
//                    s.StudentId != currentStudent.StudentId &&

//                    // Student must have an accepted class request
//                    // for this exact tutor and course.
//                    db.Requests.Any(r =>
//                        r.StudentId == s.StudentId &&
//                        r.TutorId == group.TutorId &&
//                        r.CourseId == group.CourseId &&
//                        r.Status == "Accepted") &&

//                    // Exclude active group members.
//                    !db.StudyGroupMembers.Any(m =>
//                        m.StudyGroupId == group.StudyGroupId &&
//                        m.StudentId == s.StudentId &&
//                        m.Status == "Active") &&

//                    // Exclude students who already have an invitation.
//                    !db.StudyGroupInvitations.Any(i =>
//                        i.StudyGroupId == group.StudyGroupId &&
//                        i.InvitedStudentId == s.StudentId &&
//                        (i.Status == "Pending" || i.Status == "Accepted"))
//                )
//                .Select(s => new
//                {
//                    studentId = s.StudentId,
//                    userId = s.UserId,
//                    fullName = db.Users
//                        .Where(u => u.UserId == s.UserId)
//                        .Select(u => u.FullName)
//                        .FirstOrDefault()
//                })
//                .OrderBy(s => s.fullName)
//                .ToListAsync();

//            return Ok(new
//            {
//                studyGroupId,
//                tutorId,
//                courseId,
//                totalMembers = membersCount,
//                maxStudents,
//                remainingSlots,
//                totalEligibleStudents = eligibleStudents.Count,
//                students = eligibleStudents
//            });
//        }

//        [HttpPost("add-study-group-member")]
//        public async Task<IActionResult> AddStudyGroupMember([FromBody] AddStudyGroupMemberDTO model)
//        {
//            var userIdClaim = User.FindFirst(
//                System.Security.Claims.ClaimTypes.NameIdentifier)?.Value;

//            if (!int.TryParse(userIdClaim, out int userId))
//                return Unauthorized(new { message = "Invalid login." });

//            if (model == null ||
//                model.StudyGroupId <= 0 ||
//                model.StudentId <= 0)
//            {
//                return BadRequest(new
//                {
//                    message = "Valid study group and student IDs are required."
//                });
//            }

//            var currentStudent = await db.Students
//                .FirstOrDefaultAsync(s => s.UserId == userId);

//            if (currentStudent == null)
//                return NotFound(new { message = "Student not found." });

//            var group = await db.StudyGroups
//                .FirstOrDefaultAsync(g => g.StudyGroupId == model.StudyGroupId);

//            if (group == null)
//                return NotFound(new { message = "Study group not found." });

//            if (group.CreatedByStudentId != currentStudent.StudentId)
//                return StatusCode(403, new
//                {
//                    message = "Only the group creator can invite students."
//                });

//            if (group.Status != "Open")
//                return BadRequest(new
//                {
//                    message = "This group is not open for new invitations."
//                });

//            if (model.StudentId == currentStudent.StudentId)
//                return BadRequest(new
//                {
//                    message = "You cannot invite yourself."
//                });

//            bool validTutor = await db.Tutors.AnyAsync(t =>
//                t.TutorId == group.TutorId &&
//                t.TeachingMode == "Non-Visiting" &&
//                t.Status == "Approved");

//            if (!validTutor)
//                return BadRequest(new
//                {
//                    message = "Only approved Non-Visiting tutors are allowed."
//                });

//            var selectedStudent = await db.Students
//                .FirstOrDefaultAsync(s => s.StudentId == model.StudentId);

//            if (selectedStudent == null)
//                return NotFound(new { message = "Selected student not found." });

//            // Verify accepted class request for the same tutor and course.
//            bool eligible = await db.Requests.AnyAsync(r =>
//                r.StudentId == selectedStudent.StudentId &&
//                r.TutorId == group.TutorId &&
//                r.CourseId == group.CourseId &&
//                r.Status == "Accepted");

//            if (!eligible)
//                return BadRequest(new
//                {
//                    message = "This student is not studying this course with the selected tutor."
//                });

//            // Check whether student is already an active member.
//            bool alreadyMember = await db.StudyGroupMembers.AnyAsync(m =>
//                m.StudyGroupId == group.StudyGroupId &&
//                m.StudentId == selectedStudent.StudentId &&
//                m.Status == "Active");

//            if (alreadyMember)
//                return BadRequest(new
//                {
//                    message = "This student is already a group member."
//                });

//            // Check whether an invitation is already pending.
//            bool pendingInvitation = await db.StudyGroupInvitations.AnyAsync(i =>
//                i.StudyGroupId == group.StudyGroupId &&
//                i.InvitedStudentId == selectedStudent.StudentId &&
//                i.Status == "Pending");

//            if (pendingInvitation)
//                return BadRequest(new
//                {
//                    message = "An invitation has already been sent to this student."
//                });

//            // An accepted invitation should already correspond to membership.
//            bool acceptedInvitation = await db.StudyGroupInvitations.AnyAsync(i =>
//                i.StudyGroupId == group.StudyGroupId &&
//                i.InvitedStudentId == selectedStudent.StudentId &&
//                i.Status == "Accepted");

//            if (acceptedInvitation)
//                return BadRequest(new
//                {
//                    message = "This student has already accepted an invitation."
//                });

//            int memberCount = await db.StudyGroupMembers.CountAsync(m =>
//                m.StudyGroupId == group.StudyGroupId &&
//                m.Status == "Active");

//            int maxStudents = Math.Min(group.MaxStudents, 10);

//            if (memberCount >= maxStudents)
//            {
//                group.Status = "Full";
//                await db.SaveChangesAsync();

//                return BadRequest(new
//                {
//                    message = "Group is full. Maximum 10 active members allowed.",
//                    totalMembers = memberCount,
//                    maxStudents,
//                    remainingSlots = 0
//                });
//            }

//            // IMPORTANT:
//            // Only insert into Study_Group_Invitation.
//            // Do not insert into Study_Group_Member here.
//            var invitation = new StudyGroupInvitation
//            {
//                StudyGroupId = group.StudyGroupId,
//                InvitedStudentId = selectedStudent.StudentId,
//                InvitedByStudentId = currentStudent.StudentId,
//                InvitationDate = DateTime.Now,
//                Status = "Pending"
//            };

//            db.StudyGroupInvitations.Add(invitation);

//            await db.SaveChangesAsync();

//            var inviterName = await db.Users
//                .Where(u => u.UserId == currentStudent.UserId)
//                .Select(u => u.FullName)
//                .FirstOrDefaultAsync();

//            return Ok(new
//            {
//                message = "Group invitation sent successfully. Waiting for student response.",

//                invitationId = invitation.InvitationId,
//                studyGroupId = group.StudyGroupId,
//                groupName = group.GroupName,

//                invitedStudentId = selectedStudent.StudentId,
//                invitedStudentName = await db.Users
//                    .Where(u => u.UserId == selectedStudent.UserId)
//                    .Select(u => u.FullName)
//                    .FirstOrDefaultAsync(),

//                invitedByStudentId = currentStudent.StudentId,
//                invitedByStudentName = inviterName,

//                status = invitation.Status,

//                totalMembers = memberCount,
//                maxStudents,
//                remainingSlots = maxStudents - memberCount
//            });
//        }

//        // GET: /api/Student/my-group-invitations
//        [HttpGet("my-group-invitations")]
//        public async Task<IActionResult> GetMyGroupInvitations()
//        {
//            var userIdClaim = User.FindFirst(
//                System.Security.Claims.ClaimTypes.NameIdentifier)?.Value;

//            if (!int.TryParse(userIdClaim, out int userId))
//                return Unauthorized(new { message = "Invalid login." });

//            var student = await db.Students
//                .FirstOrDefaultAsync(s => s.UserId == userId);

//            if (student == null)
//                return NotFound(new { message = "Student not found." });

//            var invitations = await (
//                from i in db.StudyGroupInvitations
//                join g in db.StudyGroups
//                    on i.StudyGroupId equals g.StudyGroupId
//                join c in db.Courses
//                    on g.CourseId equals c.CourseId
//                join t in db.Tutors
//                    on g.TutorId equals t.TutorId
//                where i.InvitedStudentId == student.StudentId
//                      && i.Status == "Pending"
//                select new
//                {
//                    invitationId = i.InvitationId,

//                    studyGroupId = g.StudyGroupId,
//                    groupName = g.GroupName,

//                    courseId = c.CourseId,
//                    courseTitle = c.CourseTitle,

//                    tutorId = t.TutorId,

//                    tutorName = db.Users
//                        .Where(u => u.UserId == t.UserId)
//                        .Select(u => u.FullName)
//                        .FirstOrDefault(),

//                    invitedByStudentId = i.InvitedByStudentId,

//                    invitedByStudentName = db.Users
//                        .Where(u => u.UserId ==
//                            db.Students
//                                .Where(s => s.StudentId == i.InvitedByStudentId)
//                                .Select(s => s.UserId)
//                                .FirstOrDefault())
//                        .Select(u => u.FullName)
//                        .FirstOrDefault(),

//                    invitationDate = i.InvitationDate,
//                    invitationStatus = i.Status,
//                    groupStatus = g.Status,
//                    g.MaxStudents
//                })
//                .OrderByDescending(i => i.invitationDate)
//                .ToListAsync();

//            var result = new List<object>();

//            foreach (var invitation in invitations)
//            {
//                int activeMembers = await db.StudyGroupMembers.CountAsync(m =>
//                    m.StudyGroupId == invitation.studyGroupId &&
//                    m.Status == "Active");

//                result.Add(new
//                {
//                    invitation.invitationId,
//                    invitation.studyGroupId,
//                    invitation.groupName,
//                    invitation.courseId,
//                    invitation.courseTitle,
//                    invitation.tutorId,
//                    invitation.tutorName,
//                    invitation.invitedByStudentId,
//                    invitation.invitedByStudentName,
//                    invitation.invitationDate,
//                    invitation.invitationStatus,
//                    totalMembers = activeMembers,
//                    maxStudents = Math.Min(invitation.MaxStudents, 10)
//                });
//            }

//            return Ok(new
//            {
//                totalInvitations = result.Count,
//                invitations = result
//            });
//        }

//        // POST: /api/Student/respond-group-invitation
//        [HttpPost("respond-group-invitation")]
//        public async Task<IActionResult> RespondGroupInvitation([FromBody] RespondGroupInvitationDTO model)
//        {
//            var userIdClaim = User.FindFirst(
//                System.Security.Claims.ClaimTypes.NameIdentifier)?.Value;

//            if (!int.TryParse(userIdClaim, out int userId))
//                return Unauthorized(new { message = "Invalid login." });

//            if (model == null || model.InvitationId <= 0)
//                return BadRequest(new
//                {
//                    message = "A valid invitation ID is required."
//                });

//            if (string.IsNullOrWhiteSpace(model.Response))
//                return BadRequest(new
//                {
//                    message = "Response is required. Choose Accept or Reject."
//                });

//            string response = model.Response.Trim();

//            if (!response.Equals("Accept", StringComparison.OrdinalIgnoreCase) &&
//                !response.Equals("Reject", StringComparison.OrdinalIgnoreCase))
//            {
//                return BadRequest(new
//                {
//                    message = "Invalid response. Only Accept or Reject is allowed."
//                });
//            }

//            var student = await db.Students
//                .FirstOrDefaultAsync(s => s.UserId == userId);

//            if (student == null)
//                return NotFound(new { message = "Student not found." });

//            await using var transaction =
//                await db.Database.BeginTransactionAsync(
//                    System.Data.IsolationLevel.Serializable);

//            try
//            {
//                var invitation = await db.StudyGroupInvitations
//                    .FirstOrDefaultAsync(i =>
//                        i.InvitationId == model.InvitationId);

//                if (invitation == null)
//                {
//                    await transaction.RollbackAsync();

//                    return NotFound(new
//                    {
//                        message = "Group invitation not found."
//                    });
//                }

//                // Only the invited student can respond.
//                if (invitation.InvitedStudentId != student.StudentId)
//                {
//                    await transaction.RollbackAsync();

//                    return StatusCode(403, new
//                    {
//                        message = "You are not authorized to respond to this invitation."
//                    });
//                }

//                if (invitation.Status != "Pending")
//                {
//                    await transaction.RollbackAsync();

//                    return BadRequest(new
//                    {
//                        message = $"This invitation has already been {invitation.Status.ToLower()}."
//                    });
//                }

//                var group = await db.StudyGroups
//                    .FirstOrDefaultAsync(g =>
//                        g.StudyGroupId == invitation.StudyGroupId);

//                if (group == null)
//                {
//                    await transaction.RollbackAsync();

//                    return NotFound(new
//                    {
//                        message = "Study group not found."
//                    });
//                }

//                // =========================================
//                // REJECT INVITATION
//                // =========================================

//                if (response.Equals("Reject", StringComparison.OrdinalIgnoreCase))
//                {
//                    invitation.Status = "Rejected";

//                    await db.SaveChangesAsync();
//                    await transaction.CommitAsync();

//                    return Ok(new
//                    {
//                        message = "Group invitation rejected successfully.",

//                        invitationId = invitation.InvitationId,
//                        studyGroupId = group.StudyGroupId,
//                        groupName = group.GroupName,

//                        studentId = student.StudentId,
//                        invitationStatus = invitation.Status,

//                        isMember = false
//                    });
//                }

//                // =========================================
//                // ACCEPT INVITATION
//                // =========================================

//                if (group.Status != "Open")
//                {
//                    await transaction.RollbackAsync();

//                    return BadRequest(new
//                    {
//                        message = "This study group is no longer open for new members.",
//                        groupStatus = group.Status
//                    });
//                }

//                // Verify the tutor is still approved and Non-Visiting.
//                bool validTutor = await db.Tutors.AnyAsync(t =>
//                    t.TutorId == group.TutorId &&
//                    t.TeachingMode == "Non-Visiting" &&
//                    t.Status == "Approved");

//                if (!validTutor)
//                {
//                    await transaction.RollbackAsync();

//                    return BadRequest(new
//                    {
//                        message = "The tutor associated with this group is no longer eligible."
//                    });
//                }

//                // Verify that the invited student still has an accepted
//                // class request for this exact tutor and course.
//                bool eligible = await db.Requests.AnyAsync(r =>
//                    r.StudentId == student.StudentId &&
//                    r.TutorId == group.TutorId &&
//                    r.CourseId == group.CourseId &&
//                    r.Status == "Accepted");

//                if (!eligible)
//                {
//                    await transaction.RollbackAsync();

//                    return BadRequest(new
//                    {
//                        message = "You are no longer eligible for this group because you do not have an accepted class request for this tutor and course."
//                    });
//                }

//                int maxStudents = Math.Min(group.MaxStudents, 10);

//                int memberCount = await db.StudyGroupMembers.CountAsync(m =>
//                    m.StudyGroupId == group.StudyGroupId &&
//                    m.Status == "Active");

//                if (memberCount >= maxStudents)
//                {
//                    group.Status = "Full";

//                    await db.SaveChangesAsync();
//                    await transaction.CommitAsync();

//                    return BadRequest(new
//                    {
//                        message = "Sorry, this group is already full. Maximum 10 active members allowed.",

//                        totalMembers = memberCount,
//                        maxStudents,
//                        remainingSlots = 0
//                    });
//                }

//                // Check if a previous Left/Removed membership exists.
//                var existingMember = await db.StudyGroupMembers
//                    .FirstOrDefaultAsync(m =>
//                        m.StudyGroupId == group.StudyGroupId &&
//                        m.StudentId == student.StudentId);

//                if (existingMember != null)
//                {
//                    if (existingMember.Status == "Active")
//                    {
//                        await transaction.RollbackAsync();

//                        return BadRequest(new
//                        {
//                            message = "You are already an active member of this group."
//                        });
//                    }

//                    // Reactivate an existing membership instead of
//                    // inserting a duplicate record.
//                    existingMember.Status = "Active";
//                    existingMember.JoinedDate = DateTime.Now;
//                }
//                else
//                {
//                    // Only ACCEPTED invitations create group memberships.
//                    var newMember = new StudyGroupMember
//                    {
//                        StudyGroupId = group.StudyGroupId,
//                        StudentId = student.StudentId,
//                        JoinedDate = DateTime.Now,
//                        Status = "Active"
//                    };

//                    db.StudyGroupMembers.Add(newMember);
//                }

//                // Update invitation status.
//                invitation.Status = "Accepted";

//                int newMemberCount = memberCount + 1;

//                // Update group status.
//                group.Status = newMemberCount >= maxStudents
//                    ? "Full"
//                    : "Open";

//                await db.SaveChangesAsync();
//                await transaction.CommitAsync();

//                return Ok(new
//                {
//                    message = "Congratulations! You have successfully joined the study group.",

//                    invitationId = invitation.InvitationId,

//                    studyGroupId = group.StudyGroupId,
//                    groupName = group.GroupName,

//                    studentId = student.StudentId,

//                    invitationStatus = invitation.Status,

//                    isMember = true,

//                    totalMembers = newMemberCount,
//                    maxStudents,
//                    remainingSlots = Math.Max(0, maxStudents - newMemberCount),

//                    groupStatus = group.Status
//                });
//            }
//            catch
//            {
//                await transaction.RollbackAsync();
//                throw;
//            }
//        }

//        [HttpGet("my-study-groups")]
//        public async Task<IActionResult> GetMyStudyGroups()
//        {
//            var userIdClaim = User.FindFirst(
//                System.Security.Claims.ClaimTypes.NameIdentifier)?.Value;

//            if (!int.TryParse(userIdClaim, out int userId))
//                return Unauthorized(new { message = "Invalid login." });

//            var student = await db.Students
//                .FirstOrDefaultAsync(s => s.UserId == userId);

//            if (student == null)
//                return NotFound(new { message = "Student not found." });

//            // Return only groups the student actively belongs to
//            // and that use an approved Non-Visiting tutor.
//            var groups = await (
//                from m in db.StudyGroupMembers
//                join g in db.StudyGroups
//                    on m.StudyGroupId equals g.StudyGroupId
//                join c in db.Courses
//                    on g.CourseId equals c.CourseId
//                join t in db.Tutors
//                    on g.TutorId equals t.TutorId
//                where m.StudentId == student.StudentId
//                      && m.Status == "Active"
//                      && t.TeachingMode == "Non-Visiting"
//                      && t.Status == "Approved"
//                select new
//                {
//                    g.StudyGroupId,
//                    g.GroupName,
//                    g.TutorId,
//                    g.CourseId,
//                    courseTitle = c.CourseTitle,
//                    tutorName = db.Users
//                        .Where(u => u.UserId == t.UserId)
//                        .Select(u => u.FullName)
//                        .FirstOrDefault(),
//                    g.CreatedByStudentId,
//                    g.MaxStudents,
//                    g.Status,
//                    m.JoinedDate
//                })
//                .OrderByDescending(g => g.JoinedDate)
//                .ToListAsync();

//            var result = new List<object>();

//            foreach (var group in groups)
//            {
//                int count = await db.StudyGroupMembers.CountAsync(m =>
//                    m.StudyGroupId == group.StudyGroupId &&
//                    m.Status == "Active");

//                int maxStudents = Math.Min(group.MaxStudents, 10);

//                result.Add(new
//                {
//                    group.StudyGroupId,
//                    group.GroupName,
//                    group.TutorId,
//                    group.tutorName,
//                    group.CourseId,
//                    group.courseTitle,
//                    group.CreatedByStudentId,
//                    maxStudents,
//                    totalMembers = count,
//                    remainingSlots = Math.Max(0, maxStudents - count),
//                    group.Status,
//                    isCreator = group.CreatedByStudentId == student.StudentId,
//                    group.JoinedDate
//                });
//            }

//            return Ok(result);
//        }

//        private double CalculateDistance(double lat1, double lon1, double lat2, double lon2)
//        {
//            // Earth radius in kilometers
//            const double R = 6371;

//            // Convert degrees to radians
//            double dLat = DegreesToRadians(lat2 - lat1);
//            double dLon = DegreesToRadians(lon2 - lon1);

//            double a = Math.Sin(dLat / 2) * Math.Sin(dLat / 2) +
//                       Math.Cos(DegreesToRadians(lat1)) *
//                       Math.Cos(DegreesToRadians(lat2)) *
//                       Math.Sin(dLon / 2) * Math.Sin(dLon / 2);

//            double c = 2 * Math.Atan2(Math.Sqrt(a), Math.Sqrt(1 - a));

//            double distance = R * c;

//            return distance;
//        }
//        private double DegreesToRadians(double degrees)
//        {
//            return degrees * (Math.PI / 180);
//        }

//        // ============================================================
//        // 2. NORMALIZE DAY
//        // Handles Mon vs Monday, Sat vs Saturday, etc.
//        // ============================================================

//        private string NormalizeDay(string day)
//        {
//            if (string.IsNullOrWhiteSpace(day))
//                return "";

//            string value = day.Trim().ToLowerInvariant();

//            switch (value)
//            {
//                case "mon":
//                case "monday":
//                    return "monday";

//                case "tue":
//                case "tues":
//                case "tuesday":
//                    return "tuesday";

//                case "wed":
//                case "wednesday":
//                    return "wednesday";

//                case "thu":
//                case "thur":
//                case "thurs":
//                case "thursday":
//                    return "thursday";

//                case "fri":
//                case "friday":
//                    return "friday";

//                case "sat":
//                case "saturday":
//                    return "saturday";

//                case "sun":
//                case "sunday":
//                    return "sunday";

//                default:
//                    return value;
//            }
//        }


//        // ============================================================
//        // 3. NORMALIZE TIME
//        // Handles spaces, capitalization and dash differences.
//        // ============================================================

//        private string NormalizeTime(string time)
//        {
//            if (string.IsNullOrWhiteSpace(time))
//                return "";

//            return time
//                .Trim()
//                .ToLowerInvariant()
//                .Replace(" ", "")
//                .Replace("–", "-")
//                .Replace("—", "-");
//        }

//        private int GetGradeOrder(string? grade)
//        {
//            string value =
//                (grade ?? "")
//                .Trim()
//                .ToUpper();

//            return value switch
//            {
//                "A+" => 1,
//                "A" => 2,
//                "A-" => 3,

//                "B+" => 4,
//                "B" => 5,
//                "B-" => 6,

//                "C+" => 7,
//                "C" => 8,
//                "C-" => 9,

//                "D+" => 10,
//                "D" => 11,
//                "D-" => 12,

//                "E+" => 13,
//                "E" => 14,
//                "E-" => 15,

//                "F" => 16,

//                _ => 99
//            };
//        }

//        private bool TryParseTimeRange(string timeRange, out TimeSpan startTime, out TimeSpan endTime)
//        {
//            startTime = TimeSpan.Zero;
//            endTime = TimeSpan.Zero;

//            if (string.IsNullOrWhiteSpace(timeRange))
//            {
//                return false;
//            }

//            string value =
//                timeRange
//                    .Trim()
//                    .ToLower()
//                    .Replace(" ", "");


//            // =====================================================
//            // EXAMPLE:
//            // 4:00-5:00pm
//            // =====================================================

//            var parts =
//                value.Split(
//                    '-',
//                    StringSplitOptions.RemoveEmptyEntries);

//            if (parts.Length != 2)
//            {
//                return false;
//            }


//            string startPart = parts[0];
//            string endPart = parts[1];


//            // =====================================================
//            // IF AM/PM ONLY EXISTS ON END TIME
//            //
//            // 4:00-5:00pm
//            //
//            // APPLY SAME AM/PM TO START
//            // =====================================================

//            bool endHasAm =
//                endPart.Contains("am");

//            bool endHasPm =
//                endPart.Contains("pm");

//            bool startHasAm =
//                startPart.Contains("am");

//            bool startHasPm =
//                startPart.Contains("pm");


//            if (!startHasAm &&
//                !startHasPm &&
//                (endHasAm || endHasPm))
//            {
//                startPart +=
//                    endHasAm ? "am" : "pm";
//            }


//            // =====================================================
//            // ADD SPACE BEFORE AM/PM
//            // =====================================================

//            startPart =
//                startPart
//                    .Replace("am", " am")
//                    .Replace("pm", " pm")
//                    .Trim();

//            endPart =
//                endPart
//                    .Replace("am", " am")
//                    .Replace("pm", " pm")
//                    .Trim();


//            // =====================================================
//            // PARSE START
//            // =====================================================

//            if (!DateTime.TryParse(
//                    startPart,
//                    out DateTime startDateTime))
//            {
//                return false;
//            }


//            // =====================================================
//            // PARSE END
//            // =====================================================

//            if (!DateTime.TryParse(
//                    endPart,
//                    out DateTime endDateTime))
//            {
//                return false;
//            }


//            startTime =
//                startDateTime.TimeOfDay;

//            endTime =
//                endDateTime.TimeOfDay;


//            // =====================================================
//            // VALID RANGE
//            // =====================================================

//            if (startTime >= endTime)
//            {
//                return false;
//            }


//            return true;
//        }

//        private bool IsTimeOverlapping(TimeSpan requestedStart, TimeSpan requestedEnd, TimeOnly bookedStart, TimeOnly bookedEnd)
//        {
//            TimeSpan bookedStartTime = bookedStart.ToTimeSpan();
//            TimeSpan bookedEndTime = bookedEnd.ToTimeSpan();

//            return
//                requestedStart < bookedEndTime &&
//                requestedEnd > bookedStartTime;
//        }

//        // =========================================================
//        // SAVE COURSE CONTENT FILE
//        // =========================================================
//        private async Task<string> SaveCourseContent(IFormFile file, int studentId, int courseId)
//        {
//            if (file == null ||
//                file.Length == 0)
//            {
//                return string.Empty;
//            }

//            // =====================================================
//            // ALLOWED FILE TYPES
//            // =====================================================

//            var allowedExtensions =
//                new HashSet<string>(
//                    StringComparer.OrdinalIgnoreCase)
//                {
//                ".pdf",
//                ".doc",
//                ".docx",
//                ".jpg",
//                ".jpeg",
//                ".png"
//                };

//            // =====================================================
//            // EXTENSION
//            // =====================================================

//            string extension =
//                Path.GetExtension(
//                    file.FileName
//                );

//            if (string.IsNullOrWhiteSpace(extension) ||
//                !allowedExtensions.Contains(extension))
//            {
//                return "Invalid";
//            }

//            // =====================================================
//            // WWWROOT
//            // =====================================================

//            string webRootPath =
//                _environment.WebRootPath;

//            if (string.IsNullOrWhiteSpace(webRootPath))
//            {
//                webRootPath =
//                    Path.Combine(
//                        Directory.GetCurrentDirectory(),
//                        "wwwroot"
//                    );
//            }

//            // =====================================================
//            // CREATE FOLDER
//            // =====================================================

//            string folder =
//                Path.Combine(
//                    webRootPath,
//                    "CourseContent"
//                );

//            if (!Directory.Exists(folder))
//            {
//                Directory.CreateDirectory(folder);
//            }

//            // =====================================================
//            // UNIQUE FILE NAME
//            // =====================================================

//            string uniqueFileName =
//                $"Student_{studentId}" +
//                $"_Course_{courseId}" +
//                extension.ToLowerInvariant();

//            // =====================================================
//            // FULL FILE PATH
//            // =====================================================

//            string fullFilePath =
//                Path.Combine(
//                    folder,
//                    uniqueFileName
//                );

//            // =====================================================
//            // SAVE FILE
//            // =====================================================

//            await using (
//                var stream =
//                    new FileStream(
//                        fullFilePath,
//                        FileMode.Create,
//                        FileAccess.Write,
//                        FileShare.None)
//            )
//            {
//                await file.CopyToAsync(stream);
//            }

//            // =====================================================
//            // DATABASE PATH
//            // =====================================================

//            return
//                "/CourseContent/" +
//                uniqueFileName;
//        }

//    }

//    //Dto stand for (Data Transfer Object)
//    public class TutorAvailableSlotDto
//    {
//        public string day { get; set; }
//        public string time { get; set; }
//        // New
//        public bool is_available { get; set; }
//        public string availability_message { get; set; }
//        public string request_type { get; set; }
//        public DateOnly? class_date { get; set; }
//        // =====================================================
//        // LT ROOM INFORMATION
//        // =====================================================

//        public int? lt_room_id { get; set; }

//        public string lt_room_name { get; set; }

//        public int? lt_room_capacity { get; set; }

//        public int? lt_booked_count { get; set; }

//        public int? lt_remaining_capacity { get; set; }

//    }

//    public class TutorSearchResultDto
//    {
//        public int tutor_id { get; set; }

//        public string? tutor_name { get; set; }

//        public string? location { get; set; }

//        public double distance { get; set; }

//        public double tutor_radius { get; set; }

//        // ==========================================
//        // COURSE INFORMATION
//        // ==========================================

//        public string? institute { get; set; }

//        public string? grade { get; set; }

//        public decimal hourly_rate { get; set; }

//        // ==========================================
//        // FEEDBACK
//        // ==========================================

//        public double average_rating { get; set; }

//        public int total_reviews { get; set; }

//        // ==========================================
//        // SLOTS
//        // ==========================================

//        public List<TutorAvailableSlotDto> common_slots { get; set; }
//            = new List<TutorAvailableSlotDto>();
//    }
//    //to get all classes of student
//    public class StudentClassDto
//    {
//        public int request_id { get; set; }
//        public string tutor_name { get; set; }
//        public string course_name { get; set; }
//        public DateTime? request_date { get; set; }
//        public string time { get; set; }
//    }


//    public class CreateRequestDto
//    {
//        public int course_id { get; set; }

//        // Each tutor has an individual day and time
//        public List<CreateTutorRequestDto> tutor_requests { get; set; } = new();

//        public string learning_mode { get; set; }

//        public int? learning_duration { get; set; }

//        public string? learning_duration_unit { get; set; }

//        public string? plan_type { get; set; }

//        public int? requested_duration_weeks { get; set; }

//        public int? requested_classes_per_week { get; set; }

//        public DateOnly? start_date { get; set; }
//    }

//    public class CreateTutorRequestDto
//    {
//        public int tutor_id { get; set; }

//        public string day { get; set; }

//        public string time { get; set; }

//        // ALL weekly slots the student selected for this
//        // tutor (exactly 1, 2 or 4 according to the
//        // enrolled course plan). When omitted, the single
//        // day/time pair above is used as the only slot.
//        public List<CreateRequestSlotDto>? slots { get; set; }
//    }

//    // One weekly slot (day + time range) selected by
//    // the student, e.g. day: "Monday",
//    // time: "4:00-5:00 pm"
//    public class CreateRequestSlotDto
//    {
//        public string day { get; set; }

//        public string time { get; set; }
//    }

//    public class StudentSaveScheduleDto
//    {
//        public string? availabilityType { get; set; }

//        public DateOnly? startDate { get; set; }

//        public DateOnly? endDate { get; set; }

//        public List<StudentSlotDto>? slots { get; set; }
//    }

//    public class StudentSlotDto
//    {
//        public string? day { get; set; }

//        public string? time { get; set; }
//    }

//    public class AddStudentCoursesDto
//    {
//        public List<int>? courseIds { get; set; }
//        public string? planKey { get; set; }
//    }

//    //Get tutor with Course
//    public class StudentTutorCourseDto
//    {
//        public int TutorId { get; set; }

//        public string TutorName { get; set; }

//        public int CourseId { get; set; }

//        public string CourseName { get; set; }

//        public bool IsCompleted { get; set; }

//        public DateTime? CompletedDate { get; set; }

//        public bool FeedbackGiven { get; set; }

//        public string Grade { get; set; }
//    }
//    public class StudentGradeRequest
//    {
//        public int CourseId { get; set; }

//        public string Grade { get; set; } = "";
//    }

//    //Give Feedback
//    public class StudentFeedbackRequest
//    {
//        public int TutorId { get; set; }
//        public int CourseId { get; set; }
//        public int Rating { get; set; }
//        public string Comment { get; set; }
//    }
//    // Single slot
//    public class studentCommonSlotDto
//    {
//        public string Day { get; set; }
//        public string Time { get; set; }
//    }

//    // Result wrapper
//    public class StudentCommonSlotDto
//    {
//        public bool Found { get; set; }
//        public List<studentCommonSlotDto> Slots { get; set; } = new();
//    }

//    //To Upload Course Content
//    public class UploadCourseContentDto
//    {
//        public int course_id { get; set; }

//        public string? description { get; set; }

//        public List<IFormFile>? files { get; set; }
//    }

//    public class UpdateCourseContentDto
//    {
//        public string? title { get; set; }

//        public string? description { get; set; }

//        public IFormFile? file { get; set; }
//    }

//    //Non-Visiting Tutor Search
//    public class NonVisitingTutorSearchResultDto
//    {
//        public int tutor_id { get; set; }

//        public string? tutor_name { get; set; }

//        public string? location { get; set; }

//        public string? qualification { get; set; }

//        public int? experience { get; set; }

//        public string? teaching_mode { get; set; }

//        public int course_id { get; set; }

//        public string? institute { get; set; }

//        public string? grade { get; set; }

//        public decimal hourly_rate { get; set; }

//        public double average_rating { get; set; }

//        public int total_reviews { get; set; }

//        public List<TutorAvailableSlotDto> common_slots { get; set; }
//            = new List<TutorAvailableSlotDto>();
//    }

//    public class AddFriendRequest
//    {
//        public int FriendStudentId { get; set; }
//    }

//    public class FriendRequestActionRequest
//    {
//        public int FriendshipId { get; set; }
//    }

//    public class CreateStudyGroupDTO
//    {
//        [Required]
//        [StringLength(100)]
//        public string GroupName { get; set; } = string.Empty;

//        [Required]
//        public int TutorId { get; set; }

//        [Required]
//        public int CourseId { get; set; }
//    }

//    public class AddStudyGroupMemberDTO
//    {
//        [Required]
//        public int StudyGroupId { get; set; }

//        [Required]
//        public int StudentId { get; set; }
//    }

//    public class RespondGroupInvitationDTO
//    {
//        public int InvitationId { get; set; }

//        // Accept or Reject
//        public string Response { get; set; }
//    }
//    public class EditStudentProfileDTO
//    {
//        public string FullName { get; set; }

//        public string Phone { get; set; }

//        public string Cnic { get; set; }

//        public string Location { get; set; }

//        public double? Latitude { get; set; }

//        public double? Longitude { get; set; }
//    }
//}