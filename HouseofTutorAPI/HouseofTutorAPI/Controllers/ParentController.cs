using HouseofTutorAPI.Models;
using HouseofTutorAPI.Services;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using System.Net.Http.Json;
using System.Security.Claims;

namespace HouseofTutorAPI.Controllers
{
    [Route("api/[controller]")]
    [ApiController]
    [Authorize]
    public class ParentController : ControllerBase
    {
        private readonly HouseofTutorContext db;
        private readonly NotificationService _notificationService;
        private readonly IWebHostEnvironment _environment;

        public ParentController(HouseofTutorContext _db, NotificationService notificationService, IWebHostEnvironment environment)
        {
            db = _db;
            _notificationService = notificationService;
            _environment = environment;
        }
        private async Task<Student?> VerifyChild(int studentId)
        {
            var userIdClaim = User.FindFirst(ClaimTypes.NameIdentifier)?.Value;

            if (string.IsNullOrEmpty(userIdClaim))
                return null;

            int userId = int.Parse(userIdClaim);

            var parent = await db.Users
                .FirstOrDefaultAsync(x => x.UserId == userId);

            if (parent == null)
                return null;

            return await db.Students.FirstOrDefaultAsync(x =>
                x.StudentId == studentId &&
                x.FatherCnic == parent.Cnic);
        }

        [HttpGet("my-children")]  // GET ALL CHILDREN OF LOGGED-IN PARENT
        public async Task<IActionResult> GetMyChildren()
        {
            try
            {
                var userIdClaim = User.FindFirst(ClaimTypes.NameIdentifier)?.Value;

                if (string.IsNullOrEmpty(userIdClaim))
                    return Unauthorized(new
                    {
                        message = "User not logged in."
                    });

                int userId = int.Parse(userIdClaim);

                var parent = await db.Users
                    .FirstOrDefaultAsync(x => x.UserId == userId);

                if (parent == null)
                {
                    return NotFound(new
                    {
                        message = "Parent not found."
                    });
                }

                if (string.IsNullOrWhiteSpace(parent.Cnic))
                {
                    return BadRequest(new
                    {
                        message = "Parent CNIC not found."
                    });
                }

                var children = await (
                    from s in db.Students
                    join u in db.Users
                        on s.UserId equals u.UserId
                    where s.FatherCnic == parent.Cnic
                     && s.FeeResponsibility != null
                  && s.FeeResponsibility.ToLower() == "byparent"
                    select new
                    {
                        s.StudentId,
                        u.UserId,
                        u.FullName,
                        u.Email,
                        u.Phone,
                        u.Cnic,
                        s.Location,
                        s.Latitude,
                        s.Longitude
                    }).ToListAsync();

                return Ok(children);
            }
            catch (Exception ex)
            {
                return StatusCode(500, new
                {
                    message = ex.Message
                });
            }
        }

        // GET CHILD PROFILE
        [HttpGet("child-profile/{studentId}")]
        public async Task<IActionResult> ChildProfile(int studentId)
        {
            try
            {
                var verify = await VerifyChild(studentId);

                if (verify == null)
                {
                    return Unauthorized(new
                    {
                        message = "This student does not belong to you."
                    });
                }

                var child = await (
                    from s in db.Students
                    join u in db.Users
                        on s.UserId equals u.UserId
                    where s.StudentId == studentId
                    select new
                    {
                        s.StudentId,
                        u.UserId,
                        u.FullName,
                        u.Email,
                        u.Phone,
                        u.Cnic,
                        s.Location,
                        s.Latitude,
                        s.Longitude
                    }).FirstOrDefaultAsync();

                if (child == null)
                {
                    return NotFound(new
                    {
                        message = "Student not found."
                    });
                }

                return Ok(child);
            }
            catch (Exception ex)
            {
                return StatusCode(500, new
                {
                    message = ex.Message
                });
            }
        }

        // GET CHILD COURSES
        [HttpGet("child-courses/{studentId}")]
        public async Task<IActionResult> ChildCourses(int studentId)
        {
            try
            {
                var verify = await VerifyChild(studentId);

                if (verify == null)
                {
                    return Unauthorized(new
                    {
                        message = "This student does not belong to you."
                    });
                }

                var courses = await (
                    from sc in db.StudentCourses
                    join c in db.Courses
                        on sc.CourseId equals c.CourseId
                    where sc.StudentId == studentId
                    select new
                    {
                        c.CourseId,
                        c.CourseTitle
                    }).ToListAsync();

                return Ok(courses);
            }
            catch (Exception ex)
            {
                return StatusCode(500, new
                {
                    message = ex.Message
                });
            }
        }


        [HttpGet("child-classes/{studentId}/{courseId}")]
        public async Task<IActionResult> ChildClasses(int studentId, int courseId)
        {
            try
            {
                var verify = await VerifyChild(studentId);

                if (verify == null)
                {
                    return Unauthorized(new
                    {
                        message = "This student does not belong to you."
                    });
                }

                var classes = await (
                    from r in db.Requests
                    join t in db.Tutors
                        on r.TutorId equals t.TutorId
                    join u in db.Users
                        on t.UserId equals u.UserId
                    join c in db.Courses
                        on r.CourseId equals c.CourseId

                    where r.StudentId == studentId
                       && r.CourseId == courseId      // <-- Filter by course

                    orderby r.ClassDate descending,
                            r.Day,
                            r.Time

                    select new ParentChildClassesDto
                    {
                        RequestId = r.RequestId,
                        TutorId = t.TutorId,
                        TutorName = u.FullName,
                        TutorEmail = u.Email,
                        TutorPhone = u.Phone,

                        CourseId = c.CourseId,
                        CourseName = c.CourseTitle,

                        RequestDate = r.RequestDate,
                        Status = r.Status,
                        Day = r.Day,
                        Time = r.Time,
                        ClassDate = r.ClassDate,
                        RequestType = r.RequestType,
                        ParentRequestId = r.ParentRequestId
                    }

                ).ToListAsync();

                return Ok(classes);
            }
            catch (Exception ex)
            {
                return StatusCode(500, new
                {
                    message = ex.Message
                });
            }
        }

        // GET CHILD SCHEDULE
        [HttpGet("child-schedule/{studentId}")]
        public async Task<IActionResult> ChildSchedule(int studentId)
        {
            try
            {
                var verify = await VerifyChild(studentId);

                if (verify == null)
                {
                    return Unauthorized(new
                    {
                        message = "This student does not belong to you."
                    });
                }

                var schedule = await db.StudentSchedules
                    .Where(x => x.StudentId == studentId)
                    .OrderBy(x => x.Day)
                    .ThenBy(x => x.Time)
                    .Select(x => new
                    {
                        x.ScheduleId,
                        x.Day,
                        x.Time,
                        x.StartDate,
                        x.EndDate,
                        x.Type
                    })
                    .ToListAsync();

                return Ok(schedule);
            }
            catch (Exception ex)
            {
                return StatusCode(500, new
                {
                    message = ex.Message
                });
            }
        }

        [HttpGet("child-tutors/{studentId}")]
        public async Task<IActionResult> ChildTutors(int studentId)
        {
            try
            {
                var verify = await VerifyChild(studentId);

                if (verify == null)
                {
                    return Unauthorized(new
                    {
                        message = "This student does not belong to you."
                    });
                }

                var tutors = await (
                    from r in db.Requests

                    join t in db.Tutors
                        on r.TutorId equals t.TutorId

                    join u in db.Users
                        on t.UserId equals u.UserId

                    join c in db.Courses
                        on r.CourseId equals c.CourseId

                    where r.StudentId == studentId
                    // && r.Status == "Accepted"

                    select new
                    {
                        TutorId = t.TutorId,

                        FullName = u.FullName,
                        Email = u.Email,
                        Phone = u.Phone,

                        Qualification = t.Qualification,
                        Experience = t.Experience,
                        Radius = t.Radius,

                        CourseTitle = c.CourseTitle
                    })
                    .ToListAsync();

                var result = tutors
                    .GroupBy(x => x.TutorId)
                    .Select(g => new
                    {
                        TutorId = g.Key,

                        FullName = g.First().FullName,
                        Email = g.First().Email,
                        Phone = g.First().Phone,

                        Qualification = g.First().Qualification,
                        Experience = g.First().Experience,
                        Radius = g.First().Radius,

                        CoursesTeaching = g
                            .Select(x => x.CourseTitle)
                            .Distinct()
                            .ToList()
                    })
                    .ToList();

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

        // GET CHILD CLASSES
        [HttpGet("child-classes/{studentId}")]
        public async Task<IActionResult> ChildClasses(int studentId)
        {
            try
            {
                var verify = await VerifyChild(studentId);

                if (verify == null)
                {
                    return Unauthorized(new
                    {
                        message = "This student does not belong to you."
                    });
                }

                var classes = await (
                    from r in db.Requests
                    join t in db.Tutors
                        on r.TutorId equals t.TutorId
                    join u in db.Users
                        on t.UserId equals u.UserId
                    join c in db.Courses
                        on r.CourseId equals c.CourseId
                    where r.StudentId == studentId
                    orderby r.ClassDate descending, r.Day, r.Time
                    select new ParentChildClassesDto
                    {
                        RequestId = r.RequestId,
                        TutorId = t.TutorId,
                        TutorName = u.FullName,
                        TutorEmail = u.Email,
                        TutorPhone = u.Phone,
                        CourseId = c.CourseId,
                        CourseName = c.CourseTitle,
                        RequestDate = r.RequestDate,
                        Status = r.Status,
                        Day = r.Day,
                        Time = r.Time,
                        ClassDate = r.ClassDate,
                        RequestType = r.RequestType,
                        ParentRequestId = r.ParentRequestId
                    }

                ).ToListAsync();

                return Ok(classes);
            }
            catch (Exception ex)
            {
                return StatusCode(500, new
                {
                    message = ex.Message
                });
            }
        }

        [Authorize]
        [HttpGet("children-fee")]
        public IActionResult GetChildrenFee()
        {
            try
            {
                int userId = int.Parse(
                    User.FindFirst(ClaimTypes.NameIdentifier)?.Value
                );

                // Get logged-in parent
                var parent = db.Users
                    .FirstOrDefault(x =>
                        x.UserId == userId &&
                        x.Role == "Parent");

                if (parent == null)
                {
                    return Unauthorized("Parent not found.");
                }

                // Get all children of this parent
                var children = db.Students
                    .Include(s => s.User)
                    .Where(s => s.FatherCnic == parent.Cnic && s.FeeResponsibility == "ByParent")
                    .ToList();

                if (!children.Any())
                {
                    return Ok(new
                    {
                        TotalFee = 0,
                        TotalPaid = 0,
                        TotalRemaining = 0,
                        Children = new List<object>()
                    });
                }

                // =====================================================
                // Preload for account resolution:
                // Tutor.user_id has NO unique constraint, so one user
                // can own more than one Tutor row. The account is
                // resolved for the exact tutor_id FIRST, then for any
                // Tutor row owned by the SAME user (same person).
                // =====================================================

                var tutorUserMap = db.Tutors
                    .AsNoTracking()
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

                var result = children.Select(student =>
                {
                    // Get all fees of this child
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

                    // Course-wise remaining
                    // + Tutor bank account details (where to transfer)
                    // + Payment history / verification status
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

                    // Child total
                    decimal childTotalFee = courseFees.Sum(x => x.TotalFee);
                    decimal childPaid = courseFees.Sum(x => x.Paid);
                    decimal childRemaining = courseFees.Sum(x => x.Remaining);

                    return new
                    {
                        StudentId = student.StudentId,

                        StudentName = student.User != null
                            ? student.User.FullName
                            : "Unknown",

                        TotalFee = childTotalFee,
                        TotalPaid = childPaid,
                        TotalRemaining = childRemaining,

                        Courses = courseFees
                    };
                }).ToList();

                // Parent overall totals
                decimal totalFee = result.Sum(x => x.TotalFee);
                decimal totalPaid = result.Sum(x => x.TotalPaid);
                decimal totalRemaining = result.Sum(x => x.TotalRemaining);

                return Ok(new
                {
                    TotalFee = totalFee,
                    TotalPaid = totalPaid,
                    TotalRemaining = totalRemaining,

                    Children = result
                });
            }
            catch (Exception ex)
            {
                return StatusCode(500, new
                {
                    message = "An error occurred while getting children fees.",
                    error = ex.Message
                });
            }
        }

        // =========================================================
        // PARENT SEND PAYMENT
        //
        // The SAME existing route accepts TWO content types:
        //   1. application/json    -> legacy { feeId, amount }
        //   2. multipart/form-data -> feeId + amount + screenshot
        //      (+ optional transactionReference)
        //
        // Authorization: the fee's student must be this parent's
        // child (FatherCnic link OR Parent_Student table).
        // Rules: amount > 0, amount <= outstanding (ACCEPTED only),
        // no duplicate pending submission, initial status Pending
        // Tutor Verification.
        // =========================================================

        [Authorize]
        [HttpPost("send-payment")]
        public async Task<IActionResult> SendPayment()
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
                // 2. JWT -> LOGGED-IN PARENT
                // =====================================================

                var userIdClaim =
                    User.FindFirst(ClaimTypes.NameIdentifier)?.Value;

                if (string.IsNullOrEmpty(userIdClaim))
                    return Unauthorized("User ID not found.");

                int userId = int.Parse(userIdClaim);

                var parent = await db.Users
                    .FirstOrDefaultAsync(x =>
                        x.UserId == userId &&
                        x.Role == "Parent");

                if (parent == null)
                    return Unauthorized("Parent not found.");


                // =====================================================
                // 3. AUTHORIZATION: fee must belong to one of the
                //    parent's children (existing CNIC link or the
                //    existing Parent_Student table)
                // =====================================================

                var fee = db.StudentCourseFees
                    .FirstOrDefault(x => x.FeeId == feeId);

                if (fee == null)
                    return NotFound();

                bool isLinkedChild = false;

                if (!string.IsNullOrWhiteSpace(parent.Cnic))
                {
                    isLinkedChild = db.Students.Any(s =>
                        s.StudentId == fee.StudentId &&
                        s.FatherCnic == parent.Cnic);
                }

                if (!isLinkedChild)
                {
                    isLinkedChild = db.ParentStudents.Any(ps =>
                        ps.ParentUserId == userId &&
                        ps.StudentId == fee.StudentId &&
                        ps.Status == "Active");
                }

                if (!isLinkedChild)
                    return Forbid();


                // =====================================================
                // 4. VALIDATE AMOUNT (> 0)
                // =====================================================

                if (decimal.Round(amount, 2) != amount)
                    return BadRequest("Amount can have at most two decimal places.");

                if (amount <= 0)
                    return BadRequest("Invalid Amount.");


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
                    return BadRequest("Amount exceeds remaining balance.");


                // =====================================================
                // 6. DUPLICATE PREVENTION: only one submission may
                //    await verification per fee (rejected ones never
                //    block a resubmission)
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
                // 7. SCREENSHOT PROOF (required on the new multipart
                //    flow; legacy JSON stays compatible)
                // =====================================================

                string? proofPath = null;

                if (request.HasFormContentType)
                {
                    if (screenshot == null || screenshot.Length == 0)
                        return BadRequest("Payment screenshot is required.");

                    proofPath = await SavePaymentProofAsync(
                        screenshot, feeId, userId);

                    if (proofPath == null)
                        return BadRequest(
                            "Invalid screenshot. Allowed types: .jpg, .jpeg, .png, .webp."
                        );
                }


                // =====================================================
                // 8. SNAPSHOT OF TUTOR'S BANK ACCOUNT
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
                // 9. CREATE PAYMENT - Pending Tutor Verification
                // =====================================================

                var payment = new Payment
                {
                    FeeId = feeId,
                    Amount = amount,
                    PaymentType = amount == remaining
                        ? "Full"
                        : "Partial",
                    PaymentDate = DateTime.Now,
                    ParentStatus = "Sent",
                    TutorStatus = "Pending",
                    PaymentStatus = "Pending",
                    SubmittedByUserId = userId,
                    TransactionReference =
                        string.IsNullOrWhiteSpace(transactionReference)
                            ? null
                            : transactionReference.Trim(),
                    PaymentProofPath = proofPath,
                    AccountId = tutorAccount?.AccountId,
                    PaidToBankName = tutorAccount?.BankName,
                    PaidToAccountHolder = tutorAccount?.AccountHolderName,
                    PaidToAccountNumber = tutorAccount?.AccountNumber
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
                // 11. IN-APP NOTIFICATION (tutor: payment submitted)
                // =====================================================

                await _notificationService
                    .TryNotifyPaymentRecordedAsync(payment.PaymentId);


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
                    error = ex.InnerException?.Message ?? ex.Message
                });
            }
        }


        // =========================================================
        // CHILDREN PAYMENT HISTORY + VERIFICATION STATUS
        // =========================================================
        [Authorize]
        [HttpGet("children-payment-history")]
        public async Task<IActionResult> GetChildrenPaymentHistory()
        {
            try
            {
                // =====================================================
                // 1. JWT -> PARENT -> CHILD STUDENT IDS
                // =====================================================

                var userIdClaim =
                    User.FindFirst(ClaimTypes.NameIdentifier)?.Value;

                if (string.IsNullOrEmpty(userIdClaim))
                    return Unauthorized("User ID not found.");

                int userId = int.Parse(userIdClaim);

                var parent = await db.Users
                    .FirstOrDefaultAsync(x =>
                        x.UserId == userId &&
                        x.Role == "Parent");

                if (parent == null)
                    return Unauthorized("Parent not found.");

                var childIds = new List<int>();

                if (!string.IsNullOrWhiteSpace(parent.Cnic))
                {
                    childIds.AddRange(
                        db.Students
                            .Where(s => s.FatherCnic == parent.Cnic)
                            .Select(s => s.StudentId));
                }

                childIds.AddRange(
                    db.ParentStudents
                        .Where(ps =>
                            ps.ParentUserId == userId &&
                            ps.Status == "Active")
                        .Select(ps => ps.StudentId));

                childIds = childIds.Distinct().ToList();


                // =====================================================
                // 2. ALL PAYMENTS ACROSS THE CHILDREN'S FEES
                // =====================================================

                var payments = (
                    from payment in db.Payments

                    join fee in db.StudentCourseFees
                        on payment.FeeId equals fee.FeeId

                    join student in db.Students
                        on fee.StudentId equals student.StudentId

                    join studentUser in db.Users
                        on student.UserId equals studentUser.UserId

                    join course in db.Courses
                        on fee.CourseId equals course.CourseId

                    join tutor in db.Tutors
                        on fee.TutorId equals tutor.TutorId

                    join tutorUser in db.Users
                        on tutor.UserId equals tutorUser.UserId

                    where childIds.Contains(fee.StudentId)

                    orderby payment.PaymentDate descending

                    select new
                    {
                        payment.PaymentId,
                        payment.FeeId,
                        StudentId = student.StudentId,
                        Student = studentUser.FullName,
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

                decimal totalFee = db.StudentCourseFees
                    .Where(f => childIds.Contains(f.StudentId))
                    .Sum(f => (decimal?)f.TotalFee) ?? 0;

                decimal totalPaid = (
                    from payment in db.Payments
                    join fee in db.StudentCourseFees
                        on payment.FeeId equals fee.FeeId
                    where childIds.Contains(fee.StudentId) &&
                          (payment.PaymentStatus == "Accepted" ||
                           payment.TutorStatus == "Received")
                    select (decimal?)payment.Amount
                ).Sum() ?? 0;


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
                return null;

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
    }
    public class ParentChildClassesDto
    {
        public int RequestId { get; set; }
        public int TutorId { get; set; }
        public string TutorName { get; set; }
        public string TutorEmail { get; set; }
        public string TutorPhone { get; set; }
        public int CourseId { get; set; }
        public string CourseName { get; set; }
        public DateTime? RequestDate { get; set; }
        public string Status { get; set; }
        public string Day { get; set; }
        public string Time { get; set; }
        public DateOnly? ClassDate { get; set; }
        public string RequestType { get; set; }
        public int? ParentRequestId { get; set; }
    }

    public class PaymentRequestDto
    {
        public int FeeId { get; set; }
        public decimal Amount { get; set; }
    }
}







































//using HouseofTutorAPI.Models;
//using HouseofTutorAPI.Services;
//using Microsoft.AspNetCore.Authorization;
//using Microsoft.AspNetCore.Http;
//using Microsoft.AspNetCore.Mvc;
//using Microsoft.EntityFrameworkCore;
//using System.Net.Http.Json;
//using System.Security.Claims;

//namespace HouseofTutorAPI.Controllers
//{
//    [Route("api/[controller]")]
//    [ApiController]
//    [Authorize]
//    public class ParentController : ControllerBase
//    {
//        private readonly HouseofTutorContext db;
//        private readonly NotificationService _notificationService;
//        private readonly IWebHostEnvironment _environment;

//        public ParentController(HouseofTutorContext _db, NotificationService notificationService, IWebHostEnvironment environment)
//        {
//            db = _db;
//            _notificationService = notificationService;
//            _environment = environment;
//        }
//        private async Task<Student?> VerifyChild(int studentId)
//        {
//            var userIdClaim = User.FindFirst(ClaimTypes.NameIdentifier)?.Value;

//            if (string.IsNullOrEmpty(userIdClaim))
//                return null;

//            int userId = int.Parse(userIdClaim);

//            var parent = await db.Users
//                .FirstOrDefaultAsync(x => x.UserId == userId);

//            if (parent == null)
//                return null;

//            return await db.Students.FirstOrDefaultAsync(x =>
//                x.StudentId == studentId &&
//                x.FatherCnic == parent.Cnic);
//        }

//        [HttpGet("my-children")]  // GET ALL CHILDREN OF LOGGED-IN PARENT
//        public async Task<IActionResult> GetMyChildren()
//        {
//            try
//            {
//                var userIdClaim = User.FindFirst(ClaimTypes.NameIdentifier)?.Value;

//                if (string.IsNullOrEmpty(userIdClaim))
//                    return Unauthorized(new
//                    {
//                        message = "User not logged in."
//                    });

//                int userId = int.Parse(userIdClaim);

//                var parent = await db.Users
//                    .FirstOrDefaultAsync(x => x.UserId == userId);

//                if (parent == null)
//                {
//                    return NotFound(new
//                    {
//                        message = "Parent not found."
//                    });
//                }

//                if (string.IsNullOrWhiteSpace(parent.Cnic))
//                {
//                    return BadRequest(new
//                    {
//                        message = "Parent CNIC not found."
//                    });
//                }

//                var children = await (
//                    from s in db.Students
//                    join u in db.Users
//                        on s.UserId equals u.UserId
//                    where s.FatherCnic == parent.Cnic
//                     && s.FeeResponsibility != null
//                  && s.FeeResponsibility.ToLower() == "byparent"
//                    select new
//                    {
//                        s.StudentId,
//                        u.UserId,
//                        u.FullName,
//                        u.Email,
//                        u.Phone,
//                        u.Cnic,
//                        s.Location,
//                        s.Latitude,
//                        s.Longitude
//                    }).ToListAsync();

//                return Ok(children);
//            }
//            catch (Exception ex)
//            {
//                return StatusCode(500, new
//                {
//                    message = ex.Message
//                });
//            }
//        }

//        // GET CHILD PROFILE
//        [HttpGet("child-profile/{studentId}")]
//        public async Task<IActionResult> ChildProfile(int studentId)
//        {
//            try
//            {
//                var verify = await VerifyChild(studentId);

//                if (verify == null)
//                {
//                    return Unauthorized(new
//                    {
//                        message = "This student does not belong to you."
//                    });
//                }

//                var child = await (
//                    from s in db.Students
//                    join u in db.Users
//                        on s.UserId equals u.UserId
//                    where s.StudentId == studentId
//                    select new
//                    {
//                        s.StudentId,
//                        u.UserId,
//                        u.FullName,
//                        u.Email,
//                        u.Phone,
//                        u.Cnic,
//                        s.Location,
//                        s.Latitude,
//                        s.Longitude
//                    }).FirstOrDefaultAsync();

//                if (child == null)
//                {
//                    return NotFound(new
//                    {
//                        message = "Student not found."
//                    });
//                }

//                return Ok(child);
//            }
//            catch (Exception ex)
//            {
//                return StatusCode(500, new
//                {
//                    message = ex.Message
//                });
//            }
//        }

//        // GET CHILD COURSES
//        [HttpGet("child-courses/{studentId}")]
//        public async Task<IActionResult> ChildCourses(int studentId)
//        {
//            try
//            {
//                var verify = await VerifyChild(studentId);

//                if (verify == null)
//                {
//                    return Unauthorized(new
//                    {
//                        message = "This student does not belong to you."
//                    });
//                }

//                var courses = await (
//                    from sc in db.StudentCourses
//                    join c in db.Courses
//                        on sc.CourseId equals c.CourseId
//                    where sc.StudentId == studentId
//                    select new
//                    {
//                        c.CourseId,
//                        c.CourseTitle
//                    }).ToListAsync();

//                return Ok(courses);
//            }
//            catch (Exception ex)
//            {
//                return StatusCode(500, new
//                {
//                    message = ex.Message
//                });
//            }
//        }


//        [HttpGet("child-classes/{studentId}/{courseId}")]
//        public async Task<IActionResult> ChildClasses(int studentId, int courseId)
//        {
//            try
//            {
//                var verify = await VerifyChild(studentId);

//                if (verify == null)
//                {
//                    return Unauthorized(new
//                    {
//                        message = "This student does not belong to you."
//                    });
//                }

//                var classes = await (
//                    from r in db.Requests
//                    join t in db.Tutors
//                        on r.TutorId equals t.TutorId
//                    join u in db.Users
//                        on t.UserId equals u.UserId
//                    join c in db.Courses
//                        on r.CourseId equals c.CourseId

//                    where r.StudentId == studentId
//                       && r.CourseId == courseId      // <-- Filter by course

//                    orderby r.ClassDate descending,
//                            r.Day,
//                            r.Time

//                    select new ParentChildClassesDto
//                    {
//                        RequestId = r.RequestId,
//                        TutorId = t.TutorId,
//                        TutorName = u.FullName,
//                        TutorEmail = u.Email,
//                        TutorPhone = u.Phone,

//                        CourseId = c.CourseId,
//                        CourseName = c.CourseTitle,

//                        RequestDate = r.RequestDate,
//                        Status = r.Status,
//                        Day = r.Day,
//                        Time = r.Time,
//                        ClassDate = r.ClassDate,
//                        RequestType = r.RequestType,
//                        ParentRequestId = r.ParentRequestId
//                    }

//                ).ToListAsync();

//                return Ok(classes);
//            }
//            catch (Exception ex)
//            {
//                return StatusCode(500, new
//                {
//                    message = ex.Message
//                });
//            }
//        }

//        // GET CHILD SCHEDULE
//        [HttpGet("child-schedule/{studentId}")]
//        public async Task<IActionResult> ChildSchedule(int studentId)
//        {
//            try
//            {
//                var verify = await VerifyChild(studentId);

//                if (verify == null)
//                {
//                    return Unauthorized(new
//                    {
//                        message = "This student does not belong to you."
//                    });
//                }

//                var schedule = await db.StudentSchedules
//                    .Where(x => x.StudentId == studentId)
//                    .OrderBy(x => x.Day)
//                    .ThenBy(x => x.Time)
//                    .Select(x => new
//                    {
//                        x.ScheduleId,
//                        x.Day,
//                        x.Time,
//                        x.StartDate,
//                        x.EndDate,
//                        x.Type
//                    })
//                    .ToListAsync();

//                return Ok(schedule);
//            }
//            catch (Exception ex)
//            {
//                return StatusCode(500, new
//                {
//                    message = ex.Message
//                });
//            }
//        }

//        [HttpGet("child-tutors/{studentId}")]
//        public async Task<IActionResult> ChildTutors(int studentId)
//        {
//            try
//            {
//                var verify = await VerifyChild(studentId);

//                if (verify == null)
//                {
//                    return Unauthorized(new
//                    {
//                        message = "This student does not belong to you."
//                    });
//                }

//                var tutors = await (
//                    from r in db.Requests

//                    join t in db.Tutors
//                        on r.TutorId equals t.TutorId

//                    join u in db.Users
//                        on t.UserId equals u.UserId

//                    join c in db.Courses
//                        on r.CourseId equals c.CourseId

//                    where r.StudentId == studentId
//                    // && r.Status == "Accepted"

//                    select new
//                    {
//                        TutorId = t.TutorId,

//                        FullName = u.FullName,
//                        Email = u.Email,
//                        Phone = u.Phone,

//                        Qualification = t.Qualification,
//                        Experience = t.Experience,
//                        Radius = t.Radius,

//                        CourseTitle = c.CourseTitle
//                    })
//                    .ToListAsync();

//                var result = tutors
//                    .GroupBy(x => x.TutorId)
//                    .Select(g => new
//                    {
//                        TutorId = g.Key,

//                        FullName = g.First().FullName,
//                        Email = g.First().Email,
//                        Phone = g.First().Phone,

//                        Qualification = g.First().Qualification,
//                        Experience = g.First().Experience,
//                        Radius = g.First().Radius,

//                        CoursesTeaching = g
//                            .Select(x => x.CourseTitle)
//                            .Distinct()
//                            .ToList()
//                    })
//                    .ToList();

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

//        // GET CHILD CLASSES
//        [HttpGet("child-classes/{studentId}")]
//        public async Task<IActionResult> ChildClasses(int studentId)
//        {
//            try
//            {
//                var verify = await VerifyChild(studentId);

//                if (verify == null)
//                {
//                    return Unauthorized(new
//                    {
//                        message = "This student does not belong to you."
//                    });
//                }

//                var classes = await (
//                    from r in db.Requests
//                    join t in db.Tutors
//                        on r.TutorId equals t.TutorId
//                    join u in db.Users
//                        on t.UserId equals u.UserId
//                    join c in db.Courses
//                        on r.CourseId equals c.CourseId
//                    where r.StudentId == studentId
//                    orderby r.ClassDate descending, r.Day, r.Time
//                    select new ParentChildClassesDto
//                    {
//                        RequestId = r.RequestId,
//                        TutorId = t.TutorId,
//                        TutorName = u.FullName,
//                        TutorEmail = u.Email,
//                        TutorPhone = u.Phone,
//                        CourseId = c.CourseId,
//                        CourseName = c.CourseTitle,
//                        RequestDate = r.RequestDate,
//                        Status = r.Status,
//                        Day = r.Day,
//                        Time = r.Time,
//                        ClassDate = r.ClassDate,
//                        RequestType = r.RequestType,
//                        ParentRequestId = r.ParentRequestId
//                    }

//                ).ToListAsync();

//                return Ok(classes);
//            }
//            catch (Exception ex)
//            {
//                return StatusCode(500, new
//                {
//                    message = ex.Message
//                });
//            }
//        }

//        [Authorize]
//        [HttpGet("children-fee")]
//        public IActionResult GetChildrenFee()
//        {
//            try
//            {
//                int userId = int.Parse(
//                    User.FindFirst(ClaimTypes.NameIdentifier)?.Value
//                );

//                // Get logged-in parent
//                var parent = db.Users
//                    .FirstOrDefault(x =>
//                        x.UserId == userId &&
//                        x.Role == "Parent");

//                if (parent == null)
//                {
//                    return Unauthorized("Parent not found.");
//                }

//                // Get all children of this parent
//                var children = db.Students
//                    .Include(s => s.User)
//                    .Where(s => s.FatherCnic == parent.Cnic && s.FeeResponsibility == "ByParent")
//                    .ToList();

//                if (!children.Any())
//                {
//                    return Ok(new
//                    {
//                        TotalFee = 0,
//                        TotalPaid = 0,
//                        TotalRemaining = 0,
//                        Children = new List<object>()
//                    });
//                }

//                // =====================================================
//                // Preload for account resolution:
//                // Tutor.user_id has NO unique constraint, so one user
//                // can own more than one Tutor row. The account is
//                // resolved for the exact tutor_id FIRST, then for any
//                // Tutor row owned by the SAME user (same person).
//                // =====================================================

//                var tutorUserMap = db.Tutors
//                    .AsNoTracking()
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

//                var result = children.Select(student =>
//                {
//                    // Get all fees of this child
//                    var fees = (
//                        from fee in db.StudentCourseFees

//                        join course in db.Courses
//                            on fee.CourseId equals course.CourseId

//                        join tutor in db.Tutors
//                            on fee.TutorId equals tutor.TutorId

//                        join tutorUser in db.Users
//                            on tutor.UserId equals tutorUser.UserId

//                        where fee.StudentId == student.StudentId

//                        select new
//                        {
//                            fee.FeeId,
//                            fee.CourseId,
//                            fee.TutorId,
//                            Course = course.CourseTitle,
//                            Tutor = tutorUser.FullName,
//                            TotalFee = fee.TotalFee,

//                            // Only ACCEPTED payments reduce the balance.
//                            // Legacy rows keep tutor_status = 'Received'.
//                            Paid = db.Payments
//                                .Where(p =>
//                                    p.FeeId == fee.FeeId &&
//                                    (p.PaymentStatus == "Accepted" ||
//                                     p.TutorStatus == "Received"))
//                                .Sum(p => (decimal?)p.Amount) ?? 0
//                        }
//                    ).ToList();

//                    // Course-wise remaining
//                    // + Tutor bank account details (where to transfer)
//                    // + Payment history / verification status
//                    var courseFees = fees.Select(f => new
//                    {
//                        f.FeeId,
//                        f.CourseId,
//                        f.TutorId,
//                        f.Course,
//                        f.Tutor,
//                        f.TotalFee,
//                        f.Paid,
//                        Remaining = f.TotalFee - f.Paid,

//                        // Active bank account of the tutor for this course
//                        // (exact tutor row first, same-user fallback next)
//                        TutorAccount = activeTutorAccounts
//                            .Where(a =>
//                                a.TutorId == f.TutorId ||
//                                (tutorUserMap.ContainsKey(f.TutorId) &&
//                                 tutorUserMap[f.TutorId] != null &&
//                                 a.UserId == tutorUserMap[f.TutorId]))
//                            .OrderByDescending(a =>
//                                a.TutorId == f.TutorId)
//                            .Select(a => new
//                            {
//                                a.AccountId,
//                                a.BankName,
//                                a.AccountHolderName,
//                                a.AccountNumber,
//                                a.AccountType
//                            })
//                            .FirstOrDefault(),

//                        // All payment submissions for this fee
//                        // (Pending / Accepted / Rejected + screenshot + reason)
//                        Payments = db.Payments
//                            .Where(p => p.FeeId == f.FeeId)
//                            .OrderByDescending(p => p.PaymentDate)
//                            .Select(p => new
//                            {
//                                p.PaymentId,
//                                p.Amount,
//                                p.PaymentType,
//                                p.PaymentDate,
//                                p.PaymentStatus,
//                                p.TutorStatus,
//                                p.ParentStatus,
//                                p.PaymentProofPath,
//                                p.TransactionReference,
//                                p.RejectionReason,
//                                p.ReviewedAt
//                            })
//                            .ToList()
//                    }).ToList();

//                    // Child total
//                    decimal childTotalFee = courseFees.Sum(x => x.TotalFee);
//                    decimal childPaid = courseFees.Sum(x => x.Paid);
//                    decimal childRemaining = courseFees.Sum(x => x.Remaining);

//                    return new
//                    {
//                        StudentId = student.StudentId,

//                        StudentName = student.User != null
//                            ? student.User.FullName
//                            : "Unknown",

//                        TotalFee = childTotalFee,
//                        TotalPaid = childPaid,
//                        TotalRemaining = childRemaining,

//                        Courses = courseFees
//                    };
//                }).ToList();

//                // Parent overall totals
//                decimal totalFee = result.Sum(x => x.TotalFee);
//                decimal totalPaid = result.Sum(x => x.TotalPaid);
//                decimal totalRemaining = result.Sum(x => x.TotalRemaining);

//                return Ok(new
//                {
//                    TotalFee = totalFee,
//                    TotalPaid = totalPaid,
//                    TotalRemaining = totalRemaining,

//                    Children = result
//                });
//            }
//            catch (Exception ex)
//            {
//                return StatusCode(500, new
//                {
//                    message = "An error occurred while getting children fees.",
//                    error = ex.Message
//                });
//            }
//        }

//        // =========================================================
//        // PARENT SEND PAYMENT
//        //
//        // The SAME existing route accepts TWO content types:
//        //   1. application/json    -> legacy { feeId, amount }
//        //   2. multipart/form-data -> feeId + amount + screenshot
//        //      (+ optional transactionReference)
//        //
//        // Authorization: the fee's student must be this parent's
//        // child (FatherCnic link OR Parent_Student table).
//        // Rules: amount > 0, amount <= outstanding (ACCEPTED only),
//        // no duplicate pending submission, initial status Pending
//        // Tutor Verification.
//        // =========================================================

//        [Authorize]
//        [HttpPost("send-payment")]
//        public async Task<IActionResult> SendPayment()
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
//                // 2. JWT -> LOGGED-IN PARENT
//                // =====================================================

//                var userIdClaim =
//                    User.FindFirst(ClaimTypes.NameIdentifier)?.Value;

//                if (string.IsNullOrEmpty(userIdClaim))
//                    return Unauthorized("User ID not found.");

//                int userId = int.Parse(userIdClaim);

//                var parent = await db.Users
//                    .FirstOrDefaultAsync(x =>
//                        x.UserId == userId &&
//                        x.Role == "Parent");

//                if (parent == null)
//                    return Unauthorized("Parent not found.");


//                // =====================================================
//                // 3. AUTHORIZATION: fee must belong to one of the
//                //    parent's children (existing CNIC link or the
//                //    existing Parent_Student table)
//                // =====================================================

//                var fee = db.StudentCourseFees
//                    .FirstOrDefault(x => x.FeeId == feeId);

//                if (fee == null)
//                    return NotFound();

//                bool isLinkedChild = false;

//                if (!string.IsNullOrWhiteSpace(parent.Cnic))
//                {
//                    isLinkedChild = db.Students.Any(s =>
//                        s.StudentId == fee.StudentId &&
//                        s.FatherCnic == parent.Cnic);
//                }

//                if (!isLinkedChild)
//                {
//                    isLinkedChild = db.ParentStudents.Any(ps =>
//                        ps.ParentUserId == userId &&
//                        ps.StudentId == fee.StudentId &&
//                        ps.Status == "Active");
//                }

//                if (!isLinkedChild)
//                    return Forbid();


//                // =====================================================
//                // 4. VALIDATE AMOUNT (> 0)
//                // =====================================================

//                if (amount <= 0)
//                    return BadRequest("Invalid Amount.");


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
//                    return BadRequest("Amount exceeds remaining balance.");


//                // =====================================================
//                // 6. DUPLICATE PREVENTION: only one submission may
//                //    await verification per fee (rejected ones never
//                //    block a resubmission)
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
//                // 7. SCREENSHOT PROOF (required on the new multipart
//                //    flow; legacy JSON stays compatible)
//                // =====================================================

//                string? proofPath = null;

//                if (request.HasFormContentType)
//                {
//                    if (screenshot == null || screenshot.Length == 0)
//                        return BadRequest("Payment screenshot is required.");

//                    proofPath = await SavePaymentProofAsync(
//                        screenshot, feeId, userId);

//                    if (proofPath == null)
//                        return BadRequest(
//                            "Invalid screenshot. Allowed types: .jpg, .jpeg, .png, .webp."
//                        );
//                }


//                // =====================================================
//                // 8. SNAPSHOT OF TUTOR'S BANK ACCOUNT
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
//                // 9. CREATE PAYMENT - Pending Tutor Verification
//                // =====================================================

//                var payment = new Payment
//                {
//                    FeeId = feeId,
//                    Amount = amount,
//                    PaymentType = amount == remaining
//                        ? "Full"
//                        : "Partial",
//                    PaymentDate = DateTime.Now,
//                    ParentStatus = "Sent",
//                    TutorStatus = "Pending",
//                    PaymentStatus = "Pending",
//                    SubmittedByUserId = userId,
//                    TransactionReference =
//                        string.IsNullOrWhiteSpace(transactionReference)
//                            ? null
//                            : transactionReference.Trim(),
//                    PaymentProofPath = proofPath,
//                    AccountId = tutorAccount?.AccountId,
//                    PaidToBankName = tutorAccount?.BankName,
//                    PaidToAccountHolder = tutorAccount?.AccountHolderName,
//                    PaidToAccountNumber = tutorAccount?.AccountNumber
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
//                // 11. IN-APP NOTIFICATION (tutor: payment submitted)
//                // =====================================================

//                await _notificationService
//                    .TryNotifyPaymentRecordedAsync(payment.PaymentId);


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
//                    error = ex.InnerException?.Message ?? ex.Message
//                });
//            }
//        }


//        // =========================================================
//        // CHILDREN PAYMENT HISTORY + VERIFICATION STATUS
//        // =========================================================
//        [Authorize]
//        [HttpGet("children-payment-history")]
//        public async Task<IActionResult> GetChildrenPaymentHistory()
//        {
//            try
//            {
//                // =====================================================
//                // 1. JWT -> PARENT -> CHILD STUDENT IDS
//                // =====================================================

//                var userIdClaim =
//                    User.FindFirst(ClaimTypes.NameIdentifier)?.Value;

//                if (string.IsNullOrEmpty(userIdClaim))
//                    return Unauthorized("User ID not found.");

//                int userId = int.Parse(userIdClaim);

//                var parent = await db.Users
//                    .FirstOrDefaultAsync(x =>
//                        x.UserId == userId &&
//                        x.Role == "Parent");

//                if (parent == null)
//                    return Unauthorized("Parent not found.");

//                var childIds = new List<int>();

//                if (!string.IsNullOrWhiteSpace(parent.Cnic))
//                {
//                    childIds.AddRange(
//                        db.Students
//                            .Where(s => s.FatherCnic == parent.Cnic)
//                            .Select(s => s.StudentId));
//                }

//                childIds.AddRange(
//                    db.ParentStudents
//                        .Where(ps =>
//                            ps.ParentUserId == userId &&
//                            ps.Status == "Active")
//                        .Select(ps => ps.StudentId));

//                childIds = childIds.Distinct().ToList();


//                // =====================================================
//                // 2. ALL PAYMENTS ACROSS THE CHILDREN'S FEES
//                // =====================================================

//                var payments = (
//                    from payment in db.Payments

//                    join fee in db.StudentCourseFees
//                        on payment.FeeId equals fee.FeeId

//                    join student in db.Students
//                        on fee.StudentId equals student.StudentId

//                    join studentUser in db.Users
//                        on student.UserId equals studentUser.UserId

//                    join course in db.Courses
//                        on fee.CourseId equals course.CourseId

//                    join tutor in db.Tutors
//                        on fee.TutorId equals tutor.TutorId

//                    join tutorUser in db.Users
//                        on tutor.UserId equals tutorUser.UserId

//                    where childIds.Contains(fee.StudentId)

//                    orderby payment.PaymentDate descending

//                    select new
//                    {
//                        payment.PaymentId,
//                        payment.FeeId,
//                        StudentId = student.StudentId,
//                        Student = studentUser.FullName,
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

//                decimal totalFee = db.StudentCourseFees
//                    .Where(f => childIds.Contains(f.StudentId))
//                    .Sum(f => (decimal?)f.TotalFee) ?? 0;

//                decimal totalPaid = (
//                    from payment in db.Payments
//                    join fee in db.StudentCourseFees
//                        on payment.FeeId equals fee.FeeId
//                    where childIds.Contains(fee.StudentId) &&
//                          (payment.PaymentStatus == "Accepted" ||
//                           payment.TutorStatus == "Received")
//                    select (decimal?)payment.Amount
//                ).Sum() ?? 0;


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
//                return null;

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
//    }
//    public class ParentChildClassesDto
//    {
//        public int RequestId { get; set; }
//        public int TutorId { get; set; }
//        public string TutorName { get; set; }
//        public string TutorEmail { get; set; }
//        public string TutorPhone { get; set; }
//        public int CourseId { get; set; }
//        public string CourseName { get; set; }
//        public DateTime? RequestDate { get; set; }
//        public string Status { get; set; }
//        public string Day { get; set; }
//        public string Time { get; set; }
//        public DateOnly? ClassDate { get; set; }
//        public string RequestType { get; set; }
//        public int? ParentRequestId { get; set; }
//    }

//    public class PaymentRequestDto
//    {
//        public int FeeId { get; set; }
//        public decimal Amount { get; set; }
//    }
//}
