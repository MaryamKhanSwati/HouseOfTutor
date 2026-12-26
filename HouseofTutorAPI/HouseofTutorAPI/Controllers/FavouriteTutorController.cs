using HouseofTutorAPI.Models;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using System.Security.Claims;

namespace HouseofTutorAPI.Controllers
{
    // ==========================================================
    // FAVOURITE TUTORS
    // ----------------------------------------------------------
    // Lets a logged-in STUDENT save tutors to a personal
    // favourites list (heart icon in the Flutter app).
    //
    // Backed by the new Student_Favourite_Tutor table
    // (Migration_Student_Favourite_Tutor.sql). It only ADDS one
    // table; no existing table, column or record is changed.
    //
    // Rules enforced here:
    //   * only users with a Student row can manage favourites,
    //   * only real Tutors (Tutor row + Users.Role = 'Tutor')
    //     can be favourited - students can never be favourited,
    //   * a student cannot favourite themselves,
    //   * no duplicate (student, tutor) pairs - checked here and
    //     guaranteed by the UNIQUE index in the database.
    //
    // The existing tutor search / booking / profile endpoints
    // are NOT touched by this feature.
    // ==========================================================

    [Route("api/[controller]")]
    [ApiController]
    [Authorize]
    public class FavouriteTutorController : ControllerBase
    {
        private readonly HouseofTutorContext db;

        public FavouriteTutorController(HouseofTutorContext _db)
        {
            db = _db;
        }

        // ============================================================
        // GET api/FavouriteTutor/my-favourites
        // Full favourite list for the Favourite Tutors screen and the
        // student dashboard: name, picture, qualification, experience,
        // rating and subjects of every saved tutor.
        // ============================================================
        [HttpGet("my-favourites")]
        public async Task<IActionResult> GetMyFavourites()
        {
            try
            {
                // ============================================================
                // STEP 1: VERIFY LOGGED-IN STUDENT
                // ============================================================

                var userIdClaim = User.FindFirst(ClaimTypes.NameIdentifier)?.Value;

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

                var student = await db.Students
                    .AsNoTracking()
                    .FirstOrDefaultAsync(s => s.UserId == userId);

                if (student == null)
                {
                    return NotFound(new
                    {
                        message = "Student profile not found. Only students can manage favourite tutors."
                    });
                }

                // ============================================================
                // STEP 2: FAVOURITE TUTOR ROWS (latest first)
                // ============================================================

                var favourites = await
                (
                    from fav in db.StudentFavouriteTutors.AsNoTracking()

                    join t in db.Tutors.AsNoTracking()
                        on fav.TutorId equals t.TutorId

                    join u in db.Users.AsNoTracking()
                        on t.UserId equals u.UserId

                    where fav.StudentId == student.StudentId

                    orderby fav.CreatedDate descending, fav.FavouriteId descending

                    select new
                    {
                        fav.FavouriteId,
                        TutorId = t.TutorId,
                        TutorName = u.FullName,
                        t.Qualification,
                        t.Experience,
                        t.TeachingMode,
                        t.Location,
                        TutorStatus = t.Status,
                        fav.CreatedDate
                    }
                ).ToListAsync();

                var tutorIds = favourites
                    .Select(f => f.TutorId)
                    .ToList();

                // ============================================================
                // STEP 3: RATINGS (same scope as the tutor search screens:
                // feedback written BY students with a numeric rating)
                // ============================================================

                var ratings = await db.Feedbacks
                    .AsNoTracking()
                    .Where(f =>
                        f.TutorId != null &&
                        tutorIds.Contains(f.TutorId.Value) &&
                        f.FeedbackBy == "Student" &&
                        f.Rating != null)
                    .GroupBy(f => f.TutorId!.Value)
                    .Select(g => new
                    {
                        TutorId = g.Key,
                        AverageRating = g.Average(x => x.Rating),
                        TotalReviews = g.Count()
                    })
                    .ToListAsync();

                var ratingsLookup = ratings.ToDictionary(x => x.TutorId);

                // ============================================================
                // STEP 4: SUBJECTS (courses the tutor teaches -
                // the existing Tutor_Course relationship, nothing new)
                // ============================================================

                var subjects = await
                (
                    from tc in db.TutorCourses.AsNoTracking()

                    join c in db.Courses.AsNoTracking()
                        on tc.CourseId equals c.CourseId

                    where
                        tutorIds.Contains(tc.TutorId) &&
                        tc.GradeVerificationStatus == "Verified"

                    orderby c.CourseTitle

                    select new
                    {
                        tc.TutorId,
                        c.CourseTitle
                    }
                ).ToListAsync();

                var subjectsLookup = subjects
                    .GroupBy(x => x.TutorId)
                    .ToDictionary(
                        g => g.Key,
                        g => g.Select(x => x.CourseTitle).ToList());

                // ============================================================
                // STEP 5: RESPONSE
                // ============================================================

                var result = favourites
                    .Select(f =>
                    {
                        ratingsLookup.TryGetValue(f.TutorId, out var rating);

                        var tutorSubjects = subjectsLookup.TryGetValue(
                            f.TutorId,
                            out var list)
                                ? list!
                                : new List<string?>();

                        return new
                        {
                            favourite_id = f.FavouriteId,
                            tutor_id = f.TutorId,
                            tutor_name = f.TutorName,

                            // The Users table has no profile-picture column;
                            // the app renders its initials avatar instead.
                            profile_picture_url = (string?)null,

                            qualification = f.Qualification,
                            experience = f.Experience,
                            teaching_mode = f.TeachingMode,
                            location = f.Location,
                            tutor_status = f.TutorStatus,

                            average_rating = rating == null
                                ? 0d
                                : Math.Round(rating.AverageRating ?? 0d, 2),
                            total_reviews = rating?.TotalReviews ?? 0,

                            subjects = tutorSubjects,

                            created_date = f.CreatedDate
                        };
                    })
                    .ToList();

                return Ok(new
                {
                    message = "Favourite tutors fetched successfully.",
                    total_favourites = result.Count,
                    favourites = result
                });
            }
            catch (Exception ex)
            {
                Console.WriteLine("MY FAVOURITES ERROR: " + ex.ToString());

                return StatusCode(500, new
                {
                    message = "An error occurred while loading favourite tutors.",
                    error = ex.Message
                });
            }
        }

        // ============================================================
        // GET api/FavouriteTutor/favourite-ids
        // Just the favourited tutor ids. Used by every tutor listing
        // screen to paint the heart icons without loading full rows.
        // ============================================================
        [HttpGet("favourite-ids")]
        public async Task<IActionResult> GetFavouriteIds()
        {
            try
            {
                var userIdClaim = User.FindFirst(ClaimTypes.NameIdentifier)?.Value;

                if (string.IsNullOrWhiteSpace(userIdClaim) ||
                    !int.TryParse(userIdClaim, out int userId))
                {
                    return Unauthorized(new
                    {
                        message = "User is not authenticated."
                    });
                }

                var student = await db.Students
                    .AsNoTracking()
                    .FirstOrDefaultAsync(s => s.UserId == userId);

                if (student == null)
                {
                    return NotFound(new
                    {
                        message = "Student profile not found. Only students can manage favourite tutors."
                    });
                }

                var tutorIds = await db.StudentFavouriteTutors
                    .AsNoTracking()
                    .Where(f => f.StudentId == student.StudentId)
                    .OrderByDescending(f => f.CreatedDate)
                    .ThenByDescending(f => f.FavouriteId)
                    .Select(f => f.TutorId)
                    .ToListAsync();

                return Ok(new
                {
                    message = "Favourite tutor ids fetched successfully.",
                    tutor_ids = tutorIds
                });
            }
            catch (Exception ex)
            {
                Console.WriteLine("FAVOURITE IDS ERROR: " + ex.ToString());

                return StatusCode(500, new
                {
                    message = "An error occurred while loading favourite tutor ids.",
                    error = ex.Message
                });
            }
        }

        // ============================================================
        // POST api/FavouriteTutor/add
        // Body: { "tutor_id": 5 }
        // Saves a tutor to the logged-in student's favourites.
        // ============================================================
        [HttpPost("add")]
        public async Task<IActionResult> AddFavourite([FromBody] AddFavouriteTutorDto? model)
        {
            try
            {
                // ============================================================
                // STEP 1: VERIFY LOGGED-IN STUDENT
                // ============================================================

                var userIdClaim = User.FindFirst(ClaimTypes.NameIdentifier)?.Value;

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

                var student = await db.Students
                    .FirstOrDefaultAsync(s => s.UserId == userId);

                if (student == null)
                {
                    return NotFound(new
                    {
                        message = "Student profile not found. Only students can manage favourite tutors."
                    });
                }

                // ============================================================
                // STEP 2: VALIDATE REQUEST
                // ============================================================

                if (model == null || model.tutor_id <= 0)
                {
                    return BadRequest(new
                    {
                        message = "Please provide a valid tutor ID."
                    });
                }

                // ============================================================
                // STEP 3: TARGET MUST BE A REAL TUTOR
                // (Users.Role = 'Tutor' + a Tutor row) - this is what
                // stops students from favouriting themselves or any
                // other student.
                // ============================================================

                var tutor = await
                (
                    from t in db.Tutors
                    join u in db.Users
                        on t.UserId equals u.UserId

                    where
                        t.TutorId == model.tutor_id &&
                        u.Role == "Tutor"

                    select new
                    {
                        t.TutorId,
                        t.UserId,
                        t.Status,
                        u.AccountStatus,
                        u.FullName
                    }
                ).FirstOrDefaultAsync();

                if (tutor == null)
                {
                    return NotFound(new
                    {
                        message = "Tutor not found. Only tutors can be added to favourites."
                    });
                }

                // ============================================================
                // STEP 4: CANNOT FAVOURITE YOURSELF
                // ============================================================

                if (tutor.UserId == userId)
                {
                    return BadRequest(new
                    {
                        message = "You cannot add yourself as a favourite."
                    });
                }

                // ============================================================
                // STEP 5: TUTOR MUST BE AVAILABLE
                // (same eligibility as the existing tutor search)
                // ============================================================

                if ((tutor.Status != "Approved" && tutor.Status != "Active") ||
                    tutor.AccountStatus != "Active")
                {
                    return BadRequest(new
                    {
                        message = "This tutor is not available to be added as a favourite."
                    });
                }

                // ============================================================
                // STEP 6: PREVENT DUPLICATE FAVOURITES
                // ============================================================

                var alreadyFavourite = await db.StudentFavouriteTutors
                    .AnyAsync(f =>
                        f.StudentId == student.StudentId &&
                        f.TutorId == model.tutor_id);

                if (alreadyFavourite)
                {
                    return BadRequest(new
                    {
                        message = "Tutor is already in your favourites.",
                        tutor_id = model.tutor_id,
                        is_favourite = true
                    });
                }

                // ============================================================
                // STEP 7: SAVE
                // ============================================================

                var favourite = new StudentFavouriteTutor
                {
                    StudentId = student.StudentId,
                    TutorId = model.tutor_id,
                    CreatedDate = DateTime.Now
                };

                db.StudentFavouriteTutors.Add(favourite);

                try
                {
                    await db.SaveChangesAsync();
                }
                catch (DbUpdateException)
                {
                    // The UNIQUE (student_id, tutor_id) index is the final
                    // guard against two parallel "add" taps racing each
                    // other. Reaching here means a duplicate row existed.
                    return BadRequest(new
                    {
                        message = "Tutor is already in your favourites.",
                        tutor_id = model.tutor_id,
                        is_favourite = true
                    });
                }

                return Ok(new
                {
                    message = "Tutor added to your favourites.",
                    tutor_id = model.tutor_id,
                    is_favourite = true
                });
            }
            catch (Exception ex)
            {
                Console.WriteLine("ADD FAVOURITE ERROR: " + ex.ToString());

                return StatusCode(500, new
                {
                    message = "An error occurred while adding the favourite tutor.",
                    error = ex.Message
                });
            }
        }

        // ============================================================
        // DELETE api/FavouriteTutor/remove/{tutorId}
        // Removes a tutor from the logged-in student's favourites.
        // ============================================================
        [HttpDelete("remove/{tutorId:int}")]
        public async Task<IActionResult> RemoveFavourite(int tutorId)
        {
            try
            {
                // ============================================================
                // STEP 1: VERIFY LOGGED-IN STUDENT
                // ============================================================

                var userIdClaim = User.FindFirst(ClaimTypes.NameIdentifier)?.Value;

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

                var student = await db.Students
                    .FirstOrDefaultAsync(s => s.UserId == userId);

                if (student == null)
                {
                    return NotFound(new
                    {
                        message = "Student profile not found. Only students can manage favourite tutors."
                    });
                }

                // ============================================================
                // STEP 2: FIND THE FAVOURITE (own list only)
                // ============================================================

                if (tutorId <= 0)
                {
                    return BadRequest(new
                    {
                        message = "Please provide a valid tutor ID."
                    });
                }

                var favourite = await db.StudentFavouriteTutors
                    .FirstOrDefaultAsync(f =>
                        f.StudentId == student.StudentId &&
                        f.TutorId == tutorId);

                if (favourite == null)
                {
                    return NotFound(new
                    {
                        message = "Tutor is not in your favourites.",
                        tutor_id = tutorId,
                        is_favourite = false
                    });
                }

                // ============================================================
                // STEP 3: REMOVE (only this student's row is deleted -
                // other students' favourite lists are untouched)
                // ============================================================

                db.StudentFavouriteTutors.Remove(favourite);
                await db.SaveChangesAsync();

                return Ok(new
                {
                    message = "Tutor removed from your favourites.",
                    tutor_id = tutorId,
                    is_favourite = false
                });
            }
            catch (Exception ex)
            {
                Console.WriteLine("REMOVE FAVOURITE ERROR: " + ex.ToString());

                return StatusCode(500, new
                {
                    message = "An error occurred while removing the favourite tutor.",
                    error = ex.Message
                });
            }
        }
    }

    // ==========================================================
    // DTOs
    // ==========================================================

    public class AddFavouriteTutorDto
    {
        public int tutor_id { get; set; }
    }
}
