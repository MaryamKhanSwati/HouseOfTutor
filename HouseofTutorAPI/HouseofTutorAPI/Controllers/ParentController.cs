using HouseofTutorAPI.Models;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using System.Data;
using System.Security.Claims;

namespace HouseofTutorAPI.Controllers
{
    [Route("api/[controller]")]
    [ApiController]
    [Authorize]
    public class ParentController : ControllerBase
    {
        private readonly HouseofTutorDbContext db;
        private readonly IWebHostEnvironment environment;

        public ParentController(
            HouseofTutorDbContext context,
            IWebHostEnvironment env)
        {
            db = context;
            environment = env;
        }

        // =====================================================
        // COMMON HELPERS
        // =====================================================

        private bool TryGetUserId(out int userId)
        {
            return int.TryParse(
                User.FindFirst(ClaimTypes.NameIdentifier)?.Value,
                out userId);
        }

        private async Task<bool> IsParent(int userId)
        {
            return await db.Users.AnyAsync(x =>
                x.UserId == userId &&
                x.Role == "Parent");
        }

        // 403 with a JSON message (Flutter can show it)
        private IActionResult Forbidden(string message)
        {
            return StatusCode(StatusCodes.Status403Forbidden,
                new { message });
        }

        // Verify that the logged-in parent is linked to the child.
        private async Task<Student?> VerifyChild(int studentId)
        {
            if (!TryGetUserId(out int userId))
                return null;

            if (!await IsParent(userId))
                return null;

            bool linked = await db.ParentStudents.AnyAsync(x =>
                x.ParentUserId == userId &&
                x.StudentId == studentId &&
                x.Status == "Active");

            if (!linked)
                return null;

            return await db.Students.FirstOrDefaultAsync(x =>
                x.StudentId == studentId);
        }

        private async Task<bool> VerifyFeeAccess(int feeId, int userId)
        {
            if (!await IsParent(userId))
                return false;

            var fee = await db.StudentCourseFees
                .FirstOrDefaultAsync(x =>
                    x.FeeId == feeId &&
                    x.FeeResponsibility == "ByParent");

            if (fee == null)
                return false;

            return await db.ParentStudents.AnyAsync(x =>
                x.ParentUserId == userId &&
                x.StudentId == fee.StudentId &&
                x.Status == "Active");
        }

        private string GetWebRoot()
        {
            string webRoot = environment.WebRootPath;

            if (string.IsNullOrWhiteSpace(webRoot))
            {
                webRoot = Path.Combine(
                    Directory.GetCurrentDirectory(),
                    "wwwroot");
            }

            return webRoot;
        }

        // =====================================================
        // GET MY CHILDREN
        // GET: api/Parent/my-children
        // =====================================================

        [HttpGet("my-children")]
        public async Task<IActionResult> GetMyChildren()
        {
            if (!TryGetUserId(out int userId))
                return Unauthorized(new { message = "Invalid login." });

            if (!await IsParent(userId))
                return Forbidden("Only parents can access this.");

            var children = await (
                from link in db.ParentStudents
                join student in db.Students
                    on link.StudentId equals student.StudentId
                join user in db.Users
                    on student.UserId equals user.UserId
                where link.ParentUserId == userId &&
                      link.Status == "Active"
                select new
                {
                    studentId = student.StudentId,
                    userId = user.UserId,
                    fullName = user.FullName,
                    email = user.Email,
                    phone = user.Phone,
                    cnic = user.Cnic,
                    location = student.Location,
                    latitude = student.Latitude,
                    longitude = student.Longitude,
                    feeResponsibility = student.FeeResponsibility,

                    // old keys kept so the Flutter app does not break
                    studentName = user.FullName,
                    studentUserId = user.UserId
                }
            ).ToListAsync();

            return Ok(new
            {
                totalChildren = children.Count,
                children
            });
        }

        // =====================================================
        // GET CHILD PROFILE
        // GET: api/Parent/child-profile/{studentId}
        // =====================================================

        [HttpGet("child-profile/{studentId}")]
        public async Task<IActionResult> ChildProfile(int studentId)
        {
            if (studentId <= 0)
                return BadRequest(new { message = "Invalid student ID." });

            if (!TryGetUserId(out _))
                return Unauthorized(new { message = "Invalid login." });

            if (await VerifyChild(studentId) == null)
                return Forbidden("This student does not belong to you.");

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
                }
            ).FirstOrDefaultAsync();

            if (child == null)
                return NotFound(new { message = "Student not found." });

            return Ok(child);
        }

        // =====================================================
        // GET CHILD COURSES
        // GET: api/Parent/child-courses/{studentId}
        // =====================================================

        [HttpGet("child-courses/{studentId}")]
        public async Task<IActionResult> ChildCourses(int studentId)
        {
            if (!TryGetUserId(out _))
                return Unauthorized(new { message = "Invalid login." });

            if (await VerifyChild(studentId) == null)
                return Forbidden("This student does not belong to you.");

            var courses = await (
                from sc in db.StudentCourses
                join c in db.Courses
                    on sc.CourseId equals c.CourseId
                where sc.StudentId == studentId
                select new
                {
                    c.CourseId,
                    c.CourseTitle
                }
            ).Distinct().ToListAsync();

            return Ok(courses);
        }

        // =====================================================
        // GET CHILD CLASSES BY COURSE
        // GET: api/Parent/child-classes/{studentId}/{courseId}
        // =====================================================

        [HttpGet("child-classes/{studentId}/{courseId}")]
        public async Task<IActionResult> ChildClassesByCourse(
            int studentId,
            int courseId)
        {
            if (!TryGetUserId(out _))
                return Unauthorized(new { message = "Invalid login." });

            if (await VerifyChild(studentId) == null)
                return Forbidden("This student does not belong to you.");

            bool courseExists = await db.StudentCourses.AnyAsync(x =>
                x.StudentId == studentId &&
                x.CourseId == courseId);

            if (!courseExists)
            {
                return NotFound(new
                {
                    message = "Course not found for this student."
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
                where r.StudentId == studentId &&
                      r.CourseId == courseId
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

        // =====================================================
        // GET ALL CHILD CLASSES
        // GET: api/Parent/child-classes/{studentId}
        // =====================================================

        [HttpGet("child-classes/{studentId}")]
        public async Task<IActionResult> ChildClasses(int studentId)
        {
            if (!TryGetUserId(out _))
                return Unauthorized(new { message = "Invalid login." });

            if (await VerifyChild(studentId) == null)
                return Forbidden("This student does not belong to you.");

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

        // =====================================================
        // GET CHILD SCHEDULE
        // GET: api/Parent/child-schedule/{studentId}
        // =====================================================

        [HttpGet("child-schedule/{studentId}")]
        public async Task<IActionResult> ChildSchedule(int studentId)
        {
            if (!TryGetUserId(out _))
                return Unauthorized(new { message = "Invalid login." });

            if (await VerifyChild(studentId) == null)
                return Forbidden("This student does not belong to you.");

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

        // =====================================================
        // GET CHILD TUTORS
        // GET: api/Parent/child-tutors/{studentId}
        // =====================================================

        [HttpGet("child-tutors/{studentId}")]
        public async Task<IActionResult> ChildTutors(int studentId)
        {
            if (!TryGetUserId(out _))
                return Unauthorized(new { message = "Invalid login." });

            if (await VerifyChild(studentId) == null)
                return Forbidden("This student does not belong to you.");

            var tutors = await (
                from r in db.Requests
                join t in db.Tutors
                    on r.TutorId equals t.TutorId
                join u in db.Users
                    on t.UserId equals u.UserId
                join c in db.Courses
                    on r.CourseId equals c.CourseId
                where r.StudentId == studentId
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
                }
            ).ToListAsync();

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

        // =====================================================
        // GET ALL CHILDREN FEES
        // GET: api/Parent/children-fee
        // =====================================================

        [HttpGet("children-fee")]
        public async Task<IActionResult> GetChildrenFee()
        {
            if (!TryGetUserId(out int userId))
                return Unauthorized(new { message = "Invalid login." });

            if (!await IsParent(userId))
                return Forbidden("Only parents can access this.");

            var children = await (
                from link in db.ParentStudents
                join student in db.Students
                    on link.StudentId equals student.StudentId
                join user in db.Users
                    on student.UserId equals user.UserId
                where link.ParentUserId == userId &&
                      link.Status == "Active" &&
                      student.FeeResponsibility == "ByParent"
                select new
                {
                    student.StudentId,
                    StudentName = user.FullName
                }
            ).ToListAsync();

            var result = new List<ChildFeeDto>();

            foreach (var student in children)
            {
                var fees = await (
                    from fee in db.StudentCourseFees
                    join course in db.Courses
                        on fee.CourseId equals course.CourseId
                    join tutor in db.Tutors
                        on fee.TutorId equals tutor.TutorId
                    join tutorUser in db.Users
                        on tutor.UserId equals tutorUser.UserId
                    where fee.StudentId == student.StudentId &&
                          fee.FeeResponsibility == "ByParent"
                    select new
                    {
                        fee.FeeId,
                        fee.CourseId,
                        Course = course.CourseTitle,
                        Tutor = tutorUser.FullName,
                        fee.TotalFee
                    }
                ).ToListAsync();

                var courseFees = new List<CourseFeeDto>();

                foreach (var fee in fees)
                {
                    decimal paid = await db.Payments
                        .Where(p =>
                            p.FeeId == fee.FeeId &&
                            p.PaymentStatus == "Accepted")
                        .SumAsync(p => (decimal?)p.Amount) ?? 0m;

                    decimal pending = await db.Payments
                        .Where(p =>
                            p.FeeId == fee.FeeId &&
                            p.PaymentStatus == "Pending")
                        .SumAsync(p => (decimal?)p.Amount) ?? 0m;

                    courseFees.Add(new CourseFeeDto
                    {
                        FeeId = fee.FeeId,
                        CourseId = fee.CourseId,
                        Course = fee.Course,
                        Tutor = fee.Tutor,
                        TotalFee = fee.TotalFee,
                        Paid = paid,
                        Pending = pending,
                        Remaining = Math.Max(0m, fee.TotalFee - paid)
                    });
                }

                result.Add(new ChildFeeDto
                {
                    StudentId = student.StudentId,
                    StudentName = student.StudentName,
                    TotalFee = courseFees.Sum(x => x.TotalFee),
                    TotalPaid = courseFees.Sum(x => x.Paid),
                    TotalRemaining = courseFees.Sum(x => x.Remaining),
                    Courses = courseFees
                });
            }

            return Ok(new
            {
                TotalFee = result.Sum(x => x.TotalFee),
                TotalPaid = result.Sum(x => x.TotalPaid),
                TotalRemaining = result.Sum(x => x.TotalRemaining),
                Children = result
            });
        }

        // =====================================================
        // GET STUDENT FEES
        // GET: api/Parent/student-fees/{studentId}
        // =====================================================

        [HttpGet("student-fees/{studentId}")]
        public async Task<IActionResult> GetStudentFees(int studentId)
        {
            if (!TryGetUserId(out _))
                return Unauthorized(new { message = "Invalid login." });

            if (await VerifyChild(studentId) == null)
                return Forbidden("This student does not belong to you.");

            var fees = await db.StudentCourseFees
                .Where(f =>
                    f.StudentId == studentId &&
                    f.FeeResponsibility == "ByParent")
                .Select(f => new
                {
                    feeId = f.FeeId,
                    studentId = f.StudentId,
                    tutorId = f.TutorId,
                    courseId = f.CourseId,
                    courseName = f.Course.CourseTitle,
                    totalFee = f.TotalFee
                })
                .ToListAsync();

            var result = new List<object>();

            foreach (var fee in fees)
            {
                decimal accepted = await db.Payments
                    .Where(p =>
                        p.FeeId == fee.feeId &&
                        p.PaymentStatus == "Accepted")
                    .SumAsync(p => (decimal?)p.Amount) ?? 0m;

                decimal pending = await db.Payments
                    .Where(p =>
                        p.FeeId == fee.feeId &&
                        p.PaymentStatus == "Pending")
                    .SumAsync(p => (decimal?)p.Amount) ?? 0m;

                result.Add(new
                {
                    fee.feeId,
                    fee.studentId,
                    fee.tutorId,
                    fee.courseId,
                    fee.courseName,
                    fee.totalFee,
                    totalAccepted = accepted,
                    totalPending = pending,
                    remainingFee = Math.Max(0m, fee.totalFee - accepted),
                    availableToSubmit = Math.Max(
                        0m,
                        fee.totalFee - accepted - pending)
                });
            }

            return Ok(new
            {
                studentId,
                fees = result
            });
        }

        // =====================================================
        // PAYMENT HISTORY OF A FEE  (NEW)
        // GET: api/Parent/payment-history/{feeId}
        // Needed so the app knows paymentId for update/delete.
        // =====================================================

        [HttpGet("payment-history/{feeId}")]
        public async Task<IActionResult> GetPaymentHistory(int feeId)
        {
            if (!TryGetUserId(out int userId))
                return Unauthorized(new { message = "Invalid login." });

            if (!await VerifyFeeAccess(feeId, userId))
                return Forbidden("You cannot access this fee.");

            var payments = await db.Payments
                .Where(p => p.FeeId == feeId)
                .OrderByDescending(p => p.PaymentDate)
                .Select(p => new
                {
                    p.PaymentId,
                    p.FeeId,
                    p.Amount,
                    p.PaymentType,
                    p.PaymentDate,
                    p.PaymentStatus,
                    p.TransactionReference,
                    p.PaymentProofPath,
                    p.PaidToBankName,
                    p.PaidToAccountHolder,
                    p.PaidToAccountNumber,
                    canEdit = p.PaymentStatus == "Pending" &&
                              p.SubmittedByUserId == userId
                })
                .ToListAsync();

            return Ok(payments);
        }

        // =====================================================
        // SAVE PAYMENT PROOF
        // =====================================================

        private async Task<string> SavePaymentProof(IFormFile file)
        {
            if (file == null || file.Length == 0)
                throw new Exception("Payment proof is required.");

            if (file.Length > 5 * 1024 * 1024)
                throw new Exception("File size cannot exceed 5 MB.");

            string extension = Path.GetExtension(file.FileName)
                .ToLowerInvariant();

            string[] allowedExtensions =
            {
                ".jpg", ".jpeg", ".png", ".pdf"
            };

            if (!allowedExtensions.Contains(extension))
                throw new Exception(
                    "Only JPG, JPEG, PNG and PDF files are allowed.");

            string folder = Path.Combine(
                GetWebRoot(),
                "uploads",
                "payment-proofs");

            Directory.CreateDirectory(folder);

            string fileName = $"{Guid.NewGuid():N}{extension}";
            string fullPath = Path.Combine(folder, fileName);

            await using (var stream = new FileStream(
                fullPath,
                FileMode.CreateNew,
                FileAccess.Write,
                FileShare.None))
            {
                await file.CopyToAsync(stream);
            }

            return $"/uploads/payment-proofs/{fileName}";
        }

        // =====================================================
        // DELETE PAYMENT PROOF FILE
        // =====================================================

        private void DeletePaymentProofFile(string? relativePath)
        {
            if (string.IsNullOrWhiteSpace(relativePath))
                return;

            string fileName = Path.GetFileName(relativePath);

            if (string.IsNullOrWhiteSpace(fileName))
                return;

            string fullPath = Path.Combine(
                GetWebRoot(),
                "uploads",
                "payment-proofs",
                fileName);

            if (System.IO.File.Exists(fullPath))
                System.IO.File.Delete(fullPath);
        }

        // =====================================================
        // GET PAYMENT DETAILS
        // GET: api/Parent/payment-details/{feeId}
        // =====================================================

        [HttpGet("payment-details/{feeId}")]
        public async Task<IActionResult> GetPaymentDetails(int feeId)
        {
            if (!TryGetUserId(out int userId))
                return Unauthorized(new { message = "Invalid login." });

            if (!await VerifyFeeAccess(feeId, userId))
                return Forbidden("You cannot access this fee.");

            var fee = await db.StudentCourseFees
                .FirstOrDefaultAsync(f => f.FeeId == feeId);

            if (fee == null)
                return NotFound(new { message = "Fee not found." });

            var account = await db.TutorPaymentAccounts
                .Where(a =>
                    a.TutorId == fee.TutorId &&
                    a.IsActive)
                .Select(a => new
                {
                    a.AccountId,
                    a.BankName,
                    a.AccountHolderName,
                    a.AccountNumber,
                    a.AccountType
                })
                .FirstOrDefaultAsync();

            if (account == null)
            {
                return NotFound(new
                {
                    message = "Tutor payment account not found."
                });
            }

            decimal accepted = await db.Payments
                .Where(p =>
                    p.FeeId == feeId &&
                    p.PaymentStatus == "Accepted")
                .SumAsync(p => (decimal?)p.Amount) ?? 0m;

            decimal pending = await db.Payments
                .Where(p =>
                    p.FeeId == feeId &&
                    p.PaymentStatus == "Pending")
                .SumAsync(p => (decimal?)p.Amount) ?? 0m;

            return Ok(new
            {
                feeId,
                totalFee = fee.TotalFee,
                totalAccepted = accepted,
                totalPending = pending,
                remainingFee = Math.Max(0m, fee.TotalFee - accepted),
                availableToSubmit = Math.Max(
                    0m,
                    fee.TotalFee - accepted - pending),
                tutorAccount = account
            });
        }

        // =====================================================
        // SUBMIT PAYMENT
        // POST: api/Parent/submit-payment
        // Content-Type: multipart/form-data
        // =====================================================

        [HttpPost("submit-payment")]
        [Consumes("multipart/form-data")]
        public async Task<IActionResult> SubmitPayment(
            [FromForm] SubmitPaymentDTO model)
        {
            if (!TryGetUserId(out int userId))
                return Unauthorized(new { message = "Invalid login." });

            if (!await IsParent(userId))
                return Forbidden("Only parents can submit payments.");

            if (model == null ||
                model.FeeId <= 0 ||
                model.Amount <= 0)
            {
                return BadRequest(new
                {
                    message = "Valid fee and amount are required."
                });
            }

            if (string.IsNullOrWhiteSpace(model.TransactionReference))
            {
                return BadRequest(new
                {
                    message = "Transaction reference is required."
                });
            }

            if (model.TransactionReference.Trim().Length > 100)
            {
                return BadRequest(new
                {
                    message = "Transaction reference cannot exceed 100 characters."
                });
            }

            if (model.ProofFile == null || model.ProofFile.Length == 0)
            {
                return BadRequest(new
                {
                    message = "Payment proof is required."
                });
            }

            if (model.ProofFile.Length > 5 * 1024 * 1024)
            {
                return BadRequest(new
                {
                    message = "Proof file cannot exceed 5 MB."
                });
            }

            string extension = Path.GetExtension(model.ProofFile.FileName)
                .ToLowerInvariant();

            if (!new[] { ".jpg", ".jpeg", ".png", ".pdf" }
                .Contains(extension))
            {
                return BadRequest(new
                {
                    message = "Only JPG, JPEG, PNG and PDF are allowed."
                });
            }

            if (!await VerifyFeeAccess(model.FeeId, userId))
                return Forbidden("You cannot pay this fee.");

            var fee = await db.StudentCourseFees
                .FirstOrDefaultAsync(f => f.FeeId == model.FeeId);

            if (fee == null)
                return NotFound(new { message = "Fee not found." });

            var account = await db.TutorPaymentAccounts
                .FirstOrDefaultAsync(a =>
                    a.TutorId == fee.TutorId &&
                    a.IsActive);

            if (account == null)
            {
                return BadRequest(new
                {
                    message = "Tutor has not added a payment account."
                });
            }

            string? relativePath = null;

            await using var transaction =
                await db.Database.BeginTransactionAsync(
                    IsolationLevel.Serializable);

            try
            {
                decimal reserved = await db.Payments
                    .Where(p =>
                        p.FeeId == fee.FeeId &&
                        (p.PaymentStatus == "Accepted" ||
                         p.PaymentStatus == "Pending"))
                    .SumAsync(p => (decimal?)p.Amount) ?? 0m;

                decimal available = fee.TotalFee - reserved;

                if (available <= 0 || model.Amount > available)
                {
                    await transaction.RollbackAsync();

                    return BadRequest(new
                    {
                        message = "Amount exceeds the available fee.",
                        availableToSubmit = Math.Max(0m, available)
                    });
                }

                relativePath = await SavePaymentProof(model.ProofFile);

                var payment = new Payment
                {
                    FeeId = fee.FeeId,
                    Amount = model.Amount,

                    PaymentType = model.Amount == available
                        ? "Full"
                        : "Partial",

                    PaymentDate = DateTime.Now,
                    ParentStatus = "Sent",
                    TutorStatus = "Pending",

                    SubmittedByUserId = userId,
                    TransactionReference =
                        model.TransactionReference.Trim(),

                    PaymentProofPath = relativePath,
                    PaymentStatus = "Pending",

                    AccountId = account.AccountId,
                    PaidToBankName = account.BankName,
                    PaidToAccountHolder = account.AccountHolderName,
                    PaidToAccountNumber = account.AccountNumber
                };

                db.Payments.Add(payment);

                await db.SaveChangesAsync();
                await transaction.CommitAsync();

                return Ok(new
                {
                    message = "Payment submitted successfully. Waiting for tutor approval.",
                    paymentId = payment.PaymentId,
                    feeId = payment.FeeId,
                    amount = payment.Amount,
                    paymentType = payment.PaymentType,
                    paymentStatus = payment.PaymentStatus,
                    paymentProofPath = payment.PaymentProofPath
                });
            }
            catch (Exception ex)
            {
                await transaction.RollbackAsync();

                if (relativePath != null)
                    DeletePaymentProofFile(relativePath);

                return StatusCode(500, new
                {
                    message = "An error occurred while submitting payment.",
                    error = ex.Message
                });
            }
        }

        // =====================================================
        // UPDATE PARENT PAYMENT
        // PUT: api/Parent/update-payment/{paymentId}
        // Content-Type: multipart/form-data
        // =====================================================

        [HttpPut("update-payment/{paymentId}")]
        [Consumes("multipart/form-data")]
        public async Task<IActionResult> UpdateParentPayment(
            int paymentId,
            [FromForm] ParentPaymentUpdateDto dto)
        {
            if (!TryGetUserId(out int userId))
                return Unauthorized(new { message = "Invalid login." });

            if (!await IsParent(userId))
                return Forbidden("Only parents can update payments.");

            if (dto == null || dto.Amount <= 0)
            {
                return BadRequest(new
                {
                    message = "Valid amount is required."
                });
            }

            if (!string.IsNullOrWhiteSpace(dto.TransactionReference) &&
                dto.TransactionReference.Trim().Length > 100)
            {
                return BadRequest(new
                {
                    message = "Transaction reference cannot exceed 100 characters."
                });
            }

            string? newProofPath = null;
            string? oldProofPath = null;

            await using var transaction =
                await db.Database.BeginTransactionAsync(
                    IsolationLevel.Serializable);

            try
            {
                var payment = await db.Payments
                    .Include(p => p.Fee)
                    .FirstOrDefaultAsync(p =>
                        p.PaymentId == paymentId);

                if (payment == null || payment.Fee == null)
                {
                    await transaction.RollbackAsync();
                    return NotFound(new
                    {
                        message = "Payment not found."
                    });
                }

                if (payment.SubmittedByUserId != userId)
                {
                    await transaction.RollbackAsync();
                    return Forbidden("This payment is not yours.");
                }

                if (payment.PaymentStatus != "Pending")
                {
                    await transaction.RollbackAsync();
                    return BadRequest(new
                    {
                        message = "Only pending payments can be updated."
                    });
                }

                var fee = payment.Fee;

                if (fee.FeeResponsibility != "ByParent")
                {
                    await transaction.RollbackAsync();
                    return BadRequest(new
                    {
                        message = "This fee is not assigned to parent."
                    });
                }

                bool linked = await db.ParentStudents.AnyAsync(x =>
                    x.ParentUserId == userId &&
                    x.StudentId == fee.StudentId &&
                    x.Status == "Active");

                if (!linked)
                {
                    await transaction.RollbackAsync();
                    return Forbidden("This student is not linked to you.");
                }

                decimal reservedAmount = await db.Payments
                    .Where(p =>
                        p.FeeId == payment.FeeId &&
                        p.PaymentId != payment.PaymentId &&
                        (p.PaymentStatus == "Accepted" ||
                         p.PaymentStatus == "Pending"))
                    .SumAsync(p => (decimal?)p.Amount) ?? 0m;

                decimal availableAmount =
                    fee.TotalFee - reservedAmount;

                if (availableAmount <= 0 ||
                    dto.Amount > availableAmount)
                {
                    await transaction.RollbackAsync();
                    return BadRequest(new
                    {
                        message = "Amount exceeds available fee.",
                        availableToSubmit = Math.Max(
                            0m,
                            availableAmount)
                    });
                }

                oldProofPath = payment.PaymentProofPath;

                // Upload a new proof only when supplied.
                if (dto.PaymentProof != null)
                {
                    newProofPath =
                        await SavePaymentProof(dto.PaymentProof);

                    payment.PaymentProofPath = newProofPath;
                }

                payment.Amount = dto.Amount;

                payment.PaymentType = dto.Amount == availableAmount
                    ? "Full"
                    : "Partial";

                payment.TransactionReference =
                    string.IsNullOrWhiteSpace(dto.TransactionReference)
                        ? null
                        : dto.TransactionReference.Trim();

                // Keep payment pending for tutor review.
                payment.PaymentStatus = "Pending";
                payment.TutorStatus = "Pending";
                payment.ParentStatus = "Sent";

                await db.SaveChangesAsync();
                await transaction.CommitAsync();

                // Remove old proof only after successful DB update.
                if (newProofPath != null)
                    DeletePaymentProofFile(oldProofPath);

                return Ok(new
                {
                    message = "Payment updated successfully.",
                    paymentId = payment.PaymentId,
                    feeId = payment.FeeId,
                    amount = payment.Amount,
                    paymentType = payment.PaymentType,
                    transactionReference =
                        payment.TransactionReference,
                    paymentStatus = payment.PaymentStatus,
                    paymentProofPath = payment.PaymentProofPath
                });
            }
            catch (Exception ex)
            {
                await transaction.RollbackAsync();

                if (newProofPath != null)
                    DeletePaymentProofFile(newProofPath);

                return StatusCode(500, new
                {
                    message = "Error updating parent payment.",
                    error = ex.Message
                });
            }
        }

        // =====================================================
        // DELETE PARENT PAYMENT
        // DELETE: api/Parent/delete-payment/{paymentId}
        // =====================================================

        [HttpDelete("delete-payment/{paymentId}")]
        public async Task<IActionResult> DeleteParentPayment(
            int paymentId)
        {
            if (!TryGetUserId(out int userId))
                return Unauthorized(new { message = "Invalid login." });

            if (!await IsParent(userId))
                return Forbidden("Only parents can delete payments.");

            var payment = await db.Payments
                .Include(p => p.Fee)
                .FirstOrDefaultAsync(p =>
                    p.PaymentId == paymentId);

            if (payment == null || payment.Fee == null)
            {
                return NotFound(new
                {
                    message = "Payment not found."
                });
            }

            if (payment.SubmittedByUserId != userId)
                return Forbidden("This payment is not yours.");

            if (payment.PaymentStatus != "Pending")
            {
                return BadRequest(new
                {
                    message = "Only pending payments can be deleted."
                });
            }

            if (payment.Fee.FeeResponsibility != "ByParent")
            {
                return BadRequest(new
                {
                    message = "This fee is not assigned to parent."
                });
            }

            bool linked = await db.ParentStudents.AnyAsync(x =>
                x.ParentUserId == userId &&
                x.StudentId == payment.Fee.StudentId &&
                x.Status == "Active");

            if (!linked)
                return Forbidden("This student is not linked to you.");

            string? proofPath = payment.PaymentProofPath;

            db.Payments.Remove(payment);

            await db.SaveChangesAsync();

            DeletePaymentProofFile(proofPath);

            return Ok(new
            {
                message = "Pending payment deleted successfully.",
                paymentId
            });
        }

        // =====================================================
        // LEGACY SEND PAYMENT API
        // POST: api/Parent/send-payment
        // =====================================================

        [HttpPost("send-payment")]
        public async Task<IActionResult> SendPayment(
            [FromBody] PaymentRequestDto model)
        {
            if (!TryGetUserId(out int userId))
                return Unauthorized(new { message = "Invalid login." });

            if (!await IsParent(userId))
                return Forbidden("Only parents can send payments.");

            if (model == null ||
                model.FeeId <= 0 ||
                model.Amount <= 0)
            {
                return BadRequest(new
                {
                    message = "Invalid fee or amount."
                });
            }

            if (!await VerifyFeeAccess(model.FeeId, userId))
                return Forbidden("You cannot pay this fee.");

            var fee = await db.StudentCourseFees
                .FirstOrDefaultAsync(x =>
                    x.FeeId == model.FeeId);

            if (fee == null)
                return NotFound(new { message = "Fee not found." });

            await using var transaction =
                await db.Database.BeginTransactionAsync(
                    IsolationLevel.Serializable);

            try
            {
                decimal reserved = await db.Payments
                    .Where(x =>
                        x.FeeId == model.FeeId &&
                        (x.PaymentStatus == "Accepted" ||
                         x.PaymentStatus == "Pending"))
                    .SumAsync(x => (decimal?)x.Amount) ?? 0m;

                decimal available = fee.TotalFee - reserved;

                if (available <= 0 || model.Amount > available)
                {
                    await transaction.RollbackAsync();
                    return BadRequest(new
                    {
                        message = "Amount exceeds available balance.",
                        availableToSubmit = Math.Max(0m, available)
                    });
                }

                var payment = new Payment
                {
                    FeeId = model.FeeId,
                    Amount = model.Amount,

                    PaymentType = model.Amount == available
                        ? "Full"
                        : "Partial",

                    PaymentDate = DateTime.Now,
                    ParentStatus = "Sent",
                    TutorStatus = "Pending",
                    PaymentStatus = "Pending",
                    SubmittedByUserId = userId
                };

                db.Payments.Add(payment);

                await db.SaveChangesAsync();
                await transaction.CommitAsync();

                return Ok(new
                {
                    message = "Payment sent successfully.",
                    paymentId = payment.PaymentId,
                    feeId = payment.FeeId,
                    amount = payment.Amount,
                    paymentStatus = payment.PaymentStatus
                });
            }
            catch (Exception ex)
            {
                await transaction.RollbackAsync();

                return StatusCode(500, new
                {
                    message = "Error sending payment.",
                    error = ex.Message
                });
            }
        }
    }

    // =====================================================
    // DTO CLASSES
    // =====================================================

    public class ParentChildClassesDto
    {
        public int RequestId { get; set; }
        public int TutorId { get; set; }
        public string TutorName { get; set; } = string.Empty;
        public string TutorEmail { get; set; } = string.Empty;
        public string TutorPhone { get; set; } = string.Empty;
        public int CourseId { get; set; }
        public string CourseName { get; set; } = string.Empty;
        public DateTime? RequestDate { get; set; }
        public string Status { get; set; } = string.Empty;
        public string Day { get; set; } = string.Empty;
        public string Time { get; set; } = string.Empty;
        public DateOnly? ClassDate { get; set; }
        public string RequestType { get; set; } = string.Empty;
        public int? ParentRequestId { get; set; }
    }

    public class PaymentRequestDto
    {
        public int FeeId { get; set; }
        public decimal Amount { get; set; }
    }

    public class ParentPaymentUpdateDto
    {
        public decimal Amount { get; set; }
        public string? TransactionReference { get; set; }

        // Optional new payment proof.
        // Existing proof remains unchanged if null.
        public IFormFile? PaymentProof { get; set; }
    }

    public class SubmitPaymentDTO
    {
        public int FeeId { get; set; }
        public decimal Amount { get; set; }
        public string TransactionReference { get; set; } = string.Empty;
        public IFormFile? ProofFile { get; set; }
    }

    // Used by children-fee (replaces the reflection code)
    public class CourseFeeDto
    {
        public int FeeId { get; set; }
        public int CourseId { get; set; }
        public string Course { get; set; } = string.Empty;
        public string Tutor { get; set; } = string.Empty;
        public decimal TotalFee { get; set; }
        public decimal Paid { get; set; }
        public decimal Pending { get; set; }
        public decimal Remaining { get; set; }
    }

    public class ChildFeeDto
    {
        public int StudentId { get; set; }
        public string StudentName { get; set; } = string.Empty;
        public decimal TotalFee { get; set; }
        public decimal TotalPaid { get; set; }
        public decimal TotalRemaining { get; set; }
        public List<CourseFeeDto> Courses { get; set; } = new();
    }
}