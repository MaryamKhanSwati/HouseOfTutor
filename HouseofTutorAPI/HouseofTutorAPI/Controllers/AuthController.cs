using Azure;
using HouseofTutorAPI.Models;
using HouseofTutorAPI.Services;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using Microsoft.IdentityModel.Tokens;
using Microsoft.Win32;
using System;
using System.IdentityModel.Tokens.Jwt;
using System.Security.Claims;
using System.Security.Principal;
using System.Text;
using static System.Net.Mime.MediaTypeNames;
using static System.Runtime.InteropServices.JavaScript.JSType;

namespace HouseofTutorAPI.Controllers
{
    [Route("api/[controller]")]
    [ApiController]
    public class AuthController : ControllerBase
    {
        private readonly HouseofTutorContext db;
        private readonly GeoService _geoService;
        private readonly IConfiguration _configuration;

        public AuthController(HouseofTutorContext _db, IConfiguration configuration, GeoService geoService)
        {
            db = _db;
            _configuration = configuration;
            _geoService = geoService;
        }

        [HttpPost("register")]
        public async Task<IActionResult> Register([FromBody] RegisterDTO dto)
        {
            using var transaction = await db.Database.BeginTransactionAsync();

            try
            {
                // =====================================================
                // 1. VALIDATE REQUEST
                // =====================================================

                if (dto == null)
                {
                    return BadRequest(new
                    {
                        message = "Invalid data."
                    });
                }

                // =====================================================
                // 2. NORMALIZE ROLE
                // =====================================================

                string role = dto.role?.Trim() ?? "";

                if (role.Equals("student", StringComparison.OrdinalIgnoreCase))
                    role = "Student";
                else if (role.Equals("tutor", StringComparison.OrdinalIgnoreCase))
                    role = "Tutor";
                else
                {
                    return BadRequest(new
                    {
                        message = "Invalid role. Only Student and Tutor can register."
                    });
                }

                // =====================================================
                // 3. NORMALIZE EMAIL
                // =====================================================

                dto.email = dto.email?.Trim().ToLower();

                if (string.IsNullOrWhiteSpace(dto.email))
                {
                    return BadRequest(new
                    {
                        message = "Email is required."
                    });
                }

                // =====================================================
                // 4. CNIC VALIDATION
                // =====================================================

                string cnic = dto.cnic?
                    .Replace("-", "")
                    .Trim() ?? "";

                if (string.IsNullOrWhiteSpace(cnic))
                {
                    return BadRequest(new
                    {
                        message = "CNIC is required."
                    });
                }

                if (cnic.Length != 13 || !cnic.All(char.IsAsciiDigit))
                {
                    return BadRequest(new
                    {
                        message = "CNIC must contain exactly 13 digits."
                    });
                }

                // =====================================================
                // 5. PHONE VALIDATION
                // =====================================================

                string phone = dto.phone?
                    .Replace("-", "")
                    .Replace(" ", "")
                    .Trim() ?? "";

                if (string.IsNullOrWhiteSpace(phone))
                {
                    return BadRequest(new
                    {
                        message = "Cell phone number is required."
                    });
                }

                if (phone.Length != 11 || !phone.All(char.IsAsciiDigit))
                {
                    return BadRequest(new
                    {
                        message = "Cell phone number must contain exactly 11 digits."
                    });
                }

                // =====================================================
                // 6. PASSWORD VALIDATION
                // =====================================================

                string password = dto.password ?? "";

                if (password.Length < 8)
                {
                    return BadRequest(new
                    {
                        message = "Password must be at least 8 characters long."
                    });
                }

                if (!password.Any(char.IsUpper))
                {
                    return BadRequest(new
                    {
                        message = "Password must contain at least one capital letter."
                    });
                }

                if (!password.Any(char.IsLower))
                {
                    return BadRequest(new
                    {
                        message = "Password must contain at least one small letter."
                    });
                }

                if (!password.Any(char.IsDigit))
                {
                    return BadRequest(new
                    {
                        message = "Password must contain at least one number."
                    });
                }

                if (!password.Any(c => !char.IsLetterOrDigit(c)))
                {
                    return BadRequest(new
                    {
                        message = "Password must contain at least one special character."
                    });
                }

                // =====================================================
                // 7. NORMALIZE FATHER CNIC
                // =====================================================

                string fatherCnic = dto.FatherCNIC?
                    .Replace("-", "")
                    .Trim() ?? "";

                // =====================================================
                // 8. STUDENT VALIDATION
                // =====================================================

                if (role == "Student")
                {
                    if (string.IsNullOrWhiteSpace(fatherCnic))
                    {
                        return BadRequest(new
                        {
                            message = "Father CNIC is required."
                        });
                    }

                    if (fatherCnic.Length != 13 ||
                        !fatherCnic.All(char.IsAsciiDigit))
                    {
                        return BadRequest(new
                        {
                            message = "Father CNIC must contain exactly 13 digits."
                        });
                    }

                    string feeResponsibility =
                        dto.feeResponsibility?.Trim() ?? "";

                    if (!feeResponsibility.Equals(
                            "ByMe",
                            StringComparison.OrdinalIgnoreCase) &&
                        !feeResponsibility.Equals(
                            "ByParent",
                            StringComparison.OrdinalIgnoreCase))
                    {
                        return BadRequest(new
                        {
                            message = "Fee responsibility must be either ByMe or ByParent."
                        });
                    }

                    // Student location is required
                    if (!dto.Latitude.HasValue ||
                        !dto.Longitude.HasValue)
                    {
                        return BadRequest(new
                        {
                            message = "Please select your location on the map."
                        });
                    }

                    // Validate coordinates
                    if (dto.Latitude.Value < -90 ||
                        dto.Latitude.Value > 90 ||
                        dto.Longitude.Value < -180 ||
                        dto.Longitude.Value > 180)
                    {
                        return BadRequest(new
                        {
                            message = "Invalid latitude or longitude."
                        });
                    }
                }

                // =====================================================
                // 9. TUTOR VALIDATION
                // =====================================================

                string? normalizedTeachingMode = null;

                if (role == "Tutor")
                {
                    string teachingMode =
                        dto.teachingMode?.Trim() ?? "";

                    if (teachingMode.Equals(
                            "Visiting",
                            StringComparison.OrdinalIgnoreCase))
                    {
                        normalizedTeachingMode = "Visiting";

                        // Radius required
                        if (!dto.radius.HasValue || dto.radius.Value <= 0)
                        {
                            return BadRequest(new
                            {
                                message = "Radius must be greater than 0 for Visiting tutors."
                            });
                        }

                        if (dto.radius.Value >
                            ExtendedRadiusPolicy.MaxAllowedRadiusKm)
                        {
                            return BadRequest(new
                            {
                                message = "Radius cannot exceed " +
                                    $"{(int)ExtendedRadiusPolicy.MaxAllowedRadiusKm} KM."
                            });
                        }

                        // EXTENDED TEACHING RADIUS (optional, Visiting only)
                        // "I Also Teach Outside My Radius": requires a
                        // "Maximum Extended Radius (KM)" greater than the
                        // normal radius. Students outside the normal radius
                        // but within it are charged double fee.
                        if (dto.teachOutsideRadius == true)
                        {
                            if (!dto.maximumExtendedRadius.HasValue)
                            {
                                return BadRequest(new
                                {
                                    message = "Maximum Extended Radius (KM) is required when I Also Teach Outside My Radius is enabled."
                                });
                            }

                            if (double.IsNaN(dto.maximumExtendedRadius.Value) ||
                                double.IsInfinity(dto.maximumExtendedRadius.Value) ||
                                dto.maximumExtendedRadius.Value <= (double)dto.radius.Value)
                            {
                                return BadRequest(new
                                {
                                    message = "Maximum Extended Radius must be greater than your normal radius."
                                });
                            }

                            if (dto.maximumExtendedRadius.Value >
                                ExtendedRadiusPolicy.MaxAllowedRadiusKm)
                            {
                                return BadRequest(new
                                {
                                    message = "Maximum Extended Radius cannot exceed " +
                                        $"{(int)ExtendedRadiusPolicy.MaxAllowedRadiusKm} KM."
                                });
                            }
                        }

                        // Location required
                        if (!dto.Latitude.HasValue ||
                            !dto.Longitude.HasValue)
                        {
                            return BadRequest(new
                            {
                                message = "Please select your teaching location on the map."
                            });
                        }

                        // Validate coordinates
                        if (dto.Latitude.Value < -90 ||
                            dto.Latitude.Value > 90 ||
                            dto.Longitude.Value < -180 ||
                            dto.Longitude.Value > 180)
                        {
                            return BadRequest(new
                            {
                                message = "Invalid latitude or longitude."
                            });
                        }
                    }
                    else if (teachingMode.Equals(
                                 "Non-Visiting",
                                 StringComparison.OrdinalIgnoreCase))
                    {
                        normalizedTeachingMode = "Non-Visiting";
                    }
                    else
                    {
                        return BadRequest(new
                        {
                            message = "Teaching mode must be either Visiting or Non-Visiting."
                        });
                    }
                }

                // =====================================================
                // 10. CHECK EXISTING EMAIL / CNIC
                // =====================================================

                if (await db.Users.AnyAsync(u => u.Email == dto.email))
                {
                    return BadRequest(new
                    {
                        message = "Email already exists."
                    });
                }

                if (await db.Users.AnyAsync(u => u.Cnic == cnic))
                {
                    return BadRequest(new
                    {
                        message = "CNIC already registered."
                    });
                }

                // =====================================================
                // 11. CREATE USER
                // =====================================================

                var user = new User
                {
                    FullName = dto.fullName?.Trim(),
                    Email = dto.email,
                    Phone = phone,
                    Cnic = cnic,
                    Password = password,
                    Role = role,

                    AccountStatus = role == "Tutor"
                        ? "Pending"
                        : "Active",

                    AccountStatusChangedAt = DateTime.UtcNow
                };

                db.Users.Add(user);

                await db.SaveChangesAsync();

                // =====================================================
                // 12. LOCATION VARIABLES
                // =====================================================

                string? savedLocation = null;
                double? savedLatitude = null;
                double? savedLongitude = null;

                // =====================================================
                // 13. STUDENT REGISTRATION
                // =====================================================

                // =====================================================
                // STUDENT REGISTRATION
                // =====================================================

                if (role == "Student")
                {
                    if (!dto.Latitude.HasValue || !dto.Longitude.HasValue)
                    {
                        return BadRequest(new
                        {
                            message = "Student location is required."
                        });
                    }

                    if (dto.Latitude.Value < -90 || dto.Latitude.Value > 90 ||
                        dto.Longitude.Value < -180 || dto.Longitude.Value > 180 ||
                        dto.Latitude.Value == 0 || dto.Longitude.Value == 0)
                    {
                        return BadRequest(new
                        {
                            message = "Invalid location coordinates."
                        });
                    }

                    // Get address using OpenStreetMap
                    string? address = await _geoService.GetAddressAsync(
                        dto.Latitude.Value,
                        dto.Longitude.Value
                    );

                    if (string.IsNullOrWhiteSpace(address))
                    {
                        address = "Unknown location";
                    }

                    var student = new Student
                    {
                        UserId = user.UserId,
                        FatherCnic = fatherCnic,

                        Location = address,
                        Latitude = dto.Latitude,
                        Longitude = dto.Longitude,

                        FeeResponsibility = dto.feeResponsibility
                    };

                    db.Students.Add(student);

                    bool parentExists = await db.Users.AnyAsync(x =>
                        x.Role == "Parent" &&
                        x.Cnic == fatherCnic);

                    if (!parentExists)
                    {
                        string parentPassword =
                            fatherCnic.Substring(fatherCnic.Length - 5, 5);

                        var parentUser = new User
                        {
                            FullName = "Parent",
                            Email = fatherCnic,
                            Phone = null,
                            Cnic = fatherCnic,
                            Password = parentPassword,
                            Role = "Parent"
                        };

                        db.Users.Add(parentUser);
                    }
                }

                // =====================================================
                // 14. TUTOR REGISTRATION
                // =====================================================

                else if (role == "Tutor")
                {
                    // Visiting tutor location
                    if (normalizedTeachingMode == "Visiting")
                    {
                        savedLatitude = dto.Latitude;
                        savedLongitude = dto.Longitude;

                        // Get address using OpenStreetMap
                        savedLocation = await _geoService.GetAddressAsync(
                            savedLatitude.Value,
                            savedLongitude.Value
                        );

                        if (string.IsNullOrWhiteSpace(savedLocation))
                        {
                            savedLocation = "Unknown location";
                        }
                    }

                    // Non-Visiting tutor:
                    // Location, Latitude and Longitude remain NULL.

                    var tutor = new Tutor
                    {
                        UserId = user.UserId,

                        Qualification = dto.qualification,

                        Experience = dto.experience ?? 0,

                        Radius = normalizedTeachingMode == "Visiting"
                            ? dto.radius
                            : null,

                        // Save location
                        Location = savedLocation,

                        // Save coordinates
                        Latitude = savedLatitude,
                        Longitude = savedLongitude,

                        Status = "Pending",

                        TeachingMode = normalizedTeachingMode,

                        // Extended Teaching Radius - Visiting tutors only.
                        // Non-Visiting tutors are always stored with the
                        // option off and no extended radius.
                        TeachOutsideRadius =
                            normalizedTeachingMode == "Visiting" &&
                            dto.teachOutsideRadius == true,

                        MaximumExtendedRadius =
                            normalizedTeachingMode == "Visiting" &&
                            dto.teachOutsideRadius == true
                                ? Math.Round(dto.maximumExtendedRadius!.Value, 2)
                                : (double?)null
                    };

                    db.Tutors.Add(tutor);
                }

                // =====================================================
                // 15. SAVE ALL CHANGES
                // =====================================================

                await db.SaveChangesAsync();

                // =====================================================
                // 16. COMMIT TRANSACTION
                // =====================================================

                await transaction.CommitAsync();

                // =====================================================
                // 17. SUCCESS RESPONSE
                // =====================================================

                return Ok(new
                {
                    message = "User registered successfully.",

                    userId = user.UserId,

                    role = role,

                    feeResponsibility =
                        role == "Student"
                            ? dto.feeResponsibility
                            : null,

                    teachingMode =
                        role == "Tutor"
                            ? normalizedTeachingMode
                            : null,

                    radius =
                        role == "Tutor" &&
                        normalizedTeachingMode == "Visiting"
                            ? dto.radius
                            : null,

                    teachOutsideRadius =
                        role == "Tutor" &&
                        normalizedTeachingMode == "Visiting" &&
                        dto.teachOutsideRadius == true,

                    maximumExtendedRadius =
                        role == "Tutor" &&
                        normalizedTeachingMode == "Visiting" &&
                        dto.teachOutsideRadius == true
                            ? dto.maximumExtendedRadius
                            : null,

                    location = savedLocation,

                    latitude = savedLatitude,

                    longitude = savedLongitude
                });
            }
            catch (Exception ex)
            {
                await transaction.RollbackAsync();

                string errorMessage = ex.Message;

                if (ex.InnerException != null)
                {
                    errorMessage += " | Inner: " +
                        ex.InnerException.Message;
                }

                return BadRequest(new
                {
                    message = errorMessage
                });
            }
        }


        [HttpPost("login")]
        public async Task<IActionResult> Login([FromBody] LoginDTO dto)
        {
            // =====================================================
            // 1. VALIDATE REQUEST
            // =====================================================

            if (dto == null ||
                string.IsNullOrWhiteSpace(dto.Email) ||
                string.IsNullOrWhiteSpace(dto.Password))
            {
                return BadRequest(new
                {
                    message = "Email/CNIC and password required"
                });
            }

            string login = dto.Email.Trim();
            string password = dto.Password.Trim();

            string normalizedEmail = login.ToLower();
            string normalizedCnic = login.Replace("-", "").Trim();

            // =====================================================
            // 2. FIND USER BY EMAIL OR CNIC
            // =====================================================

            var user = await db.Users.FirstOrDefaultAsync(u =>
                u.Email.ToLower() == normalizedEmail ||
                u.Cnic.Replace("-", "") == normalizedCnic);

            if (user == null)
            {
                return Unauthorized(new
                {
                    message = "Invalid email/CNIC"
                });
            }

            // =====================================================
            // 3. VERIFY PASSWORD
            // =====================================================

            if ((user.Password ?? "").Trim() != password)
            {
                return Unauthorized(new
                {
                    message = "Invalid password"
                });
            }

            // Reject / pending accounts may not sign in. Blocked accounts may
            // sign in, but AccountStatusMiddleware restricts their API access.
            if (string.Equals(user.AccountStatus, "Rejected", StringComparison.OrdinalIgnoreCase))
                return StatusCode(403, new { message = "Your account has been rejected by Admin.", accountStatus = "Rejected" });

            if (string.Equals(user.AccountStatus, "Pending", StringComparison.OrdinalIgnoreCase))
                return StatusCode(403, new { message = "Your account is pending Admin approval.", accountStatus = "Pending" });

            // =====================================================
            // 4. INITIALIZE ROLE DATA
            // =====================================================

            object? roleData = null;

            double? latitude = null;
            double? longitude = null;

            // =====================================================
            // 5. TUTOR LOGIN
            // =====================================================

            if (user.Role == "Tutor")
            {
                var tutor = await db.Tutors
                    .FirstOrDefaultAsync(x => x.UserId == user.UserId);

                // Tutor record must exist
                if (tutor == null)
                {
                    return Unauthorized(new
                    {
                        message = "Tutor account not found."
                    });
                }

                // Rejected Tutor
                if (string.Equals(
                    tutor.Status,
                    "Rejected",
                    StringComparison.OrdinalIgnoreCase))
                {
                    return StatusCode(403, new
                    {
                        message = "Your tutor account has been rejected by Admin."
                    });
                }

                if (string.Equals(tutor.Status, "Pending", StringComparison.OrdinalIgnoreCase))
                {
                    return StatusCode(403, new { message = "Your tutor application is pending Admin approval.", accountStatus = "Pending" });
                }

                // Blocked Tutor CAN LOGIN
                // Restricted actions will be handled by other APIs.

                roleData = new
                {
                    qualification = tutor.Qualification,
                    experience = tutor.Experience,
                    location = tutor.Location,
                    radius = tutor.Radius,
                    status = tutor.Status
                };

                latitude = tutor.Latitude;
                longitude = tutor.Longitude;
            }

            // =====================================================
            // 6. STUDENT LOGIN
            // =====================================================

            else if (user.Role == "Student")
            {
                var student = await db.Students
                    .FirstOrDefaultAsync(x => x.UserId == user.UserId);

                // Student record must exist
                if (student == null)
                {
                    return Unauthorized(new
                    {
                        message = "Student account not found."
                    });
                }

                // Rejected Student
                if (string.Equals(
                    student.Status,
                    "Rejected",
                    StringComparison.OrdinalIgnoreCase))
                {
                    return StatusCode(403, new
                    {
                        message = "Your student account has been rejected by Admin."
                    });
                }

                if (string.Equals(student.Status, "Pending", StringComparison.OrdinalIgnoreCase))
                {
                    return StatusCode(403, new { message = "Your student account is pending Admin approval.", accountStatus = "Pending" });
                }

                // Blocked Student CAN LOGIN
                // Restricted actions will be handled by other APIs.

                roleData = new
                {
                    location = student.Location,
                    status = student.Status
                };

                latitude = student.Latitude;
                longitude = student.Longitude;
            }

            // =====================================================
            // 7. PARENT LOGIN
            // =====================================================

            else if (user.Role == "Parent")
            {
                roleData = new
                {
                    access = "Parent Access"
                };
            }

            // =====================================================
            // 8. ADMIN LOGIN
            // =====================================================

            else if (user.Role == "Admin")
            {
                roleData = new
                {
                    access = "Full Admin Access"
                };
            }

            // =====================================================
            // 9. INVALID ROLE
            // =====================================================

            else
            {
                return Unauthorized(new
                {
                    message = "Invalid user role."
                });
            }

            // =====================================================
            // 10. GENERATE JWT TOKEN
            // =====================================================

            var token = GenerateJwtToken(
                user.UserId.ToString(),
                user.Role,
                user.FullName,
                user.Email,
                latitude,
                longitude
            );

            // =====================================================
            // 11. RETURN LOGIN RESPONSE
            // =====================================================

            return Ok(new
            {
                token,
                userId = user.UserId,
                role = user.Role,
                fullName = user.FullName,
                email = user.Email,
                phone = user.Phone,
                accountStatus = user.AccountStatus,
                isRestricted = string.Equals(user.AccountStatus, "Blocked", StringComparison.OrdinalIgnoreCase),
                roleData,
                latitude,
                longitude,
                message = "Login successful"
            });
        }

        [Authorize]
        [HttpPost("update-location")]
        public async Task<IActionResult> UpdateLocation([FromBody] UpdateLocationDTO dto)
        {
            try
            {
                if (dto == null)
                    return BadRequest(new { message = "Invalid data" });

                if (dto.Latitude == 0 || dto.Longitude == 0)
                    return BadRequest(new { message = "Invalid coordinates" });

                var user = await db.Users.FindAsync(dto.UserId);
                if (user == null)
                    return NotFound(new { message = "User not found" });

                var address = await _geoService.GetAddressAsync(dto.Latitude, dto.Longitude);

                Console.WriteLine($"Lat: {dto.Latitude}, Lng: {dto.Longitude}");
                Console.WriteLine($"Address from OSM: {address}");

                if (string.IsNullOrWhiteSpace(address))
                {
                    address = "Unknown location";
                }

                var role = user.Role?.Trim().ToLower();

                if (role == "student")
                {
                    var student = await db.Students
                        .FirstOrDefaultAsync(s => s.UserId == user.UserId);

                    if (student == null)
                        return NotFound(new { message = "Student not found" });

                    student.Location = address;
                    student.Latitude = dto.Latitude;
                    student.Longitude = dto.Longitude;
                }
                else if (role == "tutor")
                {
                    var tutor = await db.Tutors
                        .FirstOrDefaultAsync(t => t.UserId == user.UserId);

                    if (tutor == null)
                        return NotFound(new { message = "Tutor not found" });

                    tutor.Location = address;
                    tutor.Latitude = dto.Latitude;
                    tutor.Longitude = dto.Longitude;
                }
                else
                {
                    return BadRequest(new { message = "Invalid user role" });
                }

                await db.SaveChangesAsync();

                return Ok(new
                {
                    message = "Location updated successfully",
                    address = address,
                    latitude = dto.Latitude,
                    longitude = dto.Longitude
                });
            }
            catch (Exception ex)
            {
                Console.WriteLine(" ERROR: " + ex.Message);

                return StatusCode(500, new
                {
                    message = "Internal server error",
                    error = ex.Message
                });
            }
        }

        private string GenerateJwtToken(string userId, string role, string fullName, string email, double? latitude, double? longitude)
        {
            var keyString = _configuration["Jwt:Key"];

            if (string.IsNullOrEmpty(keyString))
                throw new Exception("JWT Key is NULL");

            if (keyString.Length < 32)
                throw new Exception("JWT Key too short (must be 32+ chars)");

            var key = new SymmetricSecurityKey(Encoding.UTF8.GetBytes(keyString));
            var creds = new SigningCredentials(key, SecurityAlgorithms.HmacSha256);

            var claims = new List<Claim>
            {
                new Claim(ClaimTypes.NameIdentifier, userId),
                new Claim(ClaimTypes.Role, role),
                new Claim(ClaimTypes.Name, fullName),
                new Claim(ClaimTypes.Email, email),

                new Claim(JwtRegisteredClaimNames.Jti, Guid.NewGuid().ToString())
            };
            if (latitude.HasValue)
                claims.Add(new Claim("latitude", latitude.Value.ToString()));

            if (longitude.HasValue)
                claims.Add(new Claim("longitude", longitude.Value.ToString()));

            var token = new JwtSecurityToken(
                issuer: _configuration["Jwt:Issuer"],
                audience: _configuration["Jwt:Audience"],
                claims: claims,
                expires: DateTime.UtcNow.AddDays(7),
                signingCredentials: creds
            );

            return new JwtSecurityTokenHandler().WriteToken(token);
        }
    }

    public class RegisterDTO
    {
        public string fullName { get; set; }
        public string email { get; set; }
        public string phone { get; set; }
        public string cnic { get; set; }
        public string password { get; set; }
        public string role { get; set; }

        // Tutor details
        public string? qualification { get; set; }
        public int? experience { get; set; }
        public int? radius { get; set; }
        public string? teachingMode { get; set; }

        // Extended Teaching Radius (optional, Visiting tutors only)
        public bool? teachOutsideRadius { get; set; }
        public double? maximumExtendedRadius { get; set; }

        // Student details
        public string? FatherCNIC { get; set; }
        public string? feeResponsibility { get; set; }

        // Location for Student and Tutor
        public double? Latitude { get; set; }
        public double? Longitude { get; set; }

        // Optional address
        public string? location { get; set; }
    }

    public class LoginDTO
    {
        public string? Email { get; set; }
        public string? Password { get; set; }
    }

    public class UpdateLocationDTO
    {
        public int UserId { get; set; }
        public double Latitude { get; set; }
        public double Longitude { get; set; }
    }
}