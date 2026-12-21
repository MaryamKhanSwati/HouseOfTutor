using HouseofTutorAPI.Models;
using HouseofTutorAPI.Services;
using HouseofTutorAPI.Hubs;
using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.AspNetCore.Http.Features;
using Microsoft.AspNetCore.Server.Kestrel.Core;
using Microsoft.EntityFrameworkCore;
using Microsoft.IdentityModel.Tokens;
using System.Text;

var builder = WebApplication.CreateBuilder(args);

var jwtSettings = builder.Configuration.GetSection("Jwt");

// JWT
builder.Services
    .AddAuthentication(JwtBearerDefaults.AuthenticationScheme)
    .AddJwtBearer(options =>
    {
        options.RequireHttpsMetadata = false;
        options.SaveToken = true;

        options.TokenValidationParameters = new TokenValidationParameters
        {
            ValidateIssuer = true,
            ValidateAudience = true,
            ValidateLifetime = true,
            ValidateIssuerSigningKey = true,

            ValidIssuer = jwtSettings["Issuer"],
            ValidAudience = jwtSettings["Audience"],

            IssuerSigningKey = new SymmetricSecurityKey(
                Encoding.UTF8.GetBytes(
                    jwtSettings["Key"] ??
                    throw new InvalidOperationException("JWT Key is missing.")
                )
            )
        };

        // SignalR's WebSocket transport sends the JWT as access_token in the
        // query string. Read it only on the chat hub path; regular API calls
        // continue to use the Authorization: Bearer header.
        options.Events = new JwtBearerEvents
        {
            OnMessageReceived = context =>
            {
                var accessToken = context.Request.Query["access_token"];
                var path = context.HttpContext.Request.Path;
                if (!string.IsNullOrEmpty(accessToken) && path.StartsWithSegments("/hubs/chat"))
                    context.Token = accessToken;
                return Task.CompletedTask;
            }
        };
    });

// FILE UPLOAD
builder.Services.Configure<FormOptions>(options =>
{
    options.MultipartBodyLengthLimit = 100 * 1024 * 1024;
    options.ValueLengthLimit = int.MaxValue;
    options.MultipartHeadersLengthLimit = int.MaxValue;
});

// KESTREL
builder.WebHost.ConfigureKestrel(options =>
{
    options.Limits.MaxRequestBodySize = 100 * 1024 * 1024;
    options.Limits.MinRequestBodyDataRate = null;
    options.Limits.MinResponseDataRate = null;
});

builder.WebHost.UseUrls("http://0.0.0.0:5058");
// CONTROLLERS
builder.Services.AddControllers();
builder.Services.AddSignalR();

// SWAGGER
builder.Services.AddEndpointsApiExplorer();
builder.Services.AddSwaggerGen();

// DATABASE
builder.Services.AddDbContext<HouseofTutorContext>(options =>
{
    options.UseSqlServer(
        builder.Configuration.GetConnectionString("dbcs")
    );
});

// CORS
builder.Services.AddCors(options =>
{
    options.AddPolicy("AllowFlutter", policy =>
    {
        policy
            .AllowAnyOrigin()
            .AllowAnyMethod()
            .AllowAnyHeader();
    });
});

// SERVICES
builder.Services.AddMemoryCache();
builder.Services.AddHttpClient<GeoService>();
builder.Services.AddHttpClient<ITravelTimeService, TravelTimeService>(client =>
{
    client.Timeout = TimeSpan.FromSeconds(10);
});
builder.Services.AddScoped<CourseLeaveService>();
builder.Services.AddScoped<NotificationService>();
builder.Services.AddHostedService<UpcomingClassNotificationService>();
builder.Services.AddHostedService<TutorRequestQueueService>();
builder.Services.AddHostedService<ClassReminderService>();

// BUILD
var app = builder.Build();

app.UseStaticFiles();

if (app.Environment.IsDevelopment())
{
    app.UseSwagger();
    app.UseSwaggerUI();
}

app.UseRouting();

app.UseCors("AllowFlutter");

app.UseAuthentication();
app.UseMiddleware<AccountStatusMiddleware>();
app.UseAuthorization();

app.MapControllers();
app.MapHub<ChatHub>("/hubs/chat");

app.Run();































//using HouseofTutorAPI.Models;
//using HouseofTutorAPI.Services;
//using Microsoft.AspNetCore.Authentication.JwtBearer;
//using Microsoft.AspNetCore.Http.Features;
//using Microsoft.AspNetCore.Server.Kestrel.Core;
//using Microsoft.EntityFrameworkCore;
//using Microsoft.IdentityModel.Tokens;
//using System.Text;

//var builder = WebApplication.CreateBuilder(args);

//var jwtSettings = builder.Configuration.GetSection("Jwt");

//// JWT
//builder.Services
//    .AddAuthentication(JwtBearerDefaults.AuthenticationScheme)
//    .AddJwtBearer(options =>
//    {
//        options.RequireHttpsMetadata = false;
//        options.SaveToken = true;

//        options.TokenValidationParameters = new TokenValidationParameters
//        {
//            ValidateIssuer = true,
//            ValidateAudience = true,
//            ValidateLifetime = true,
//            ValidateIssuerSigningKey = true,

//            ValidIssuer = jwtSettings["Issuer"],
//            ValidAudience = jwtSettings["Audience"],

//            IssuerSigningKey = new SymmetricSecurityKey(
//                Encoding.UTF8.GetBytes(
//                    jwtSettings["Key"] ??
//                    throw new InvalidOperationException("JWT Key is missing.")
//                )
//            )
//        };
//    });

//// FILE UPLOAD
//builder.Services.Configure<FormOptions>(options =>
//{
//    options.MultipartBodyLengthLimit = 100 * 1024 * 1024;
//    options.ValueLengthLimit = int.MaxValue;
//    options.MultipartHeadersLengthLimit = int.MaxValue;
//});

//// KESTREL
//builder.WebHost.ConfigureKestrel(options =>
//{
//    options.Limits.MaxRequestBodySize = 100 * 1024 * 1024;
//    options.Limits.MinRequestBodyDataRate = null;
//    options.Limits.MinResponseDataRate = null;
//});

//builder.WebHost.UseUrls("http://0.0.0.0:5058");
//// CONTROLLERS
//builder.Services.AddControllers();

//// SWAGGER
//builder.Services.AddEndpointsApiExplorer();
//builder.Services.AddSwaggerGen();

//// DATABASE
//builder.Services.AddDbContext<HouseofTutorContext>(options =>
//{
//    options.UseSqlServer(
//        builder.Configuration.GetConnectionString("dbcs")
//    );
//});

//// CORS
//builder.Services.AddCors(options =>
//{
//    options.AddPolicy("AllowFlutter", policy =>
//    {
//        policy
//            .AllowAnyOrigin()
//            .AllowAnyMethod()
//            .AllowAnyHeader();
//    });
//});

//// SERVICES
//builder.Services.AddMemoryCache();
//builder.Services.AddHttpClient<GeoService>();
//builder.Services.AddHttpClient<ITravelTimeService, TravelTimeService>(client =>
//{
//    client.Timeout = TimeSpan.FromSeconds(10);
//});
//builder.Services.AddScoped<CourseLeaveService>();
//builder.Services.AddScoped<NotificationService>();
//builder.Services.AddHostedService<UpcomingClassNotificationService>();
//builder.Services.AddHostedService<TutorRequestQueueService>();
//builder.Services.AddHostedService<ClassReminderService>();

//// BUILD
//var app = builder.Build();

//app.UseStaticFiles();

//if (app.Environment.IsDevelopment())
//{
//    app.UseSwagger();
//    app.UseSwaggerUI();
//}

//app.UseRouting();

//app.UseCors("AllowFlutter");

//app.UseAuthentication();
//app.UseMiddleware<AccountStatusMiddleware>();
//app.UseAuthorization();

//app.MapControllers();

//app.Run();































////using HouseofTutorAPI.Models;
////using HouseofTutorAPI.Services;
////using Microsoft.AspNetCore.Authentication.JwtBearer;
////using Microsoft.AspNetCore.Http.Features;
////using Microsoft.AspNetCore.Server.Kestrel.Core;
////using Microsoft.EntityFrameworkCore;
////using Microsoft.IdentityModel.Tokens;
////using System.Text;

////var builder = WebApplication.CreateBuilder(args);

////var jwtSettings = builder.Configuration.GetSection("Jwt");

////// JWT
////builder.Services
////    .AddAuthentication(JwtBearerDefaults.AuthenticationScheme)
////    .AddJwtBearer(options =>
////    {
////        options.RequireHttpsMetadata = false;
////        options.SaveToken = true;

////        options.TokenValidationParameters = new TokenValidationParameters
////        {
////            ValidateIssuer = true,
////            ValidateAudience = true,
////            ValidateLifetime = true,
////            ValidateIssuerSigningKey = true,

////            ValidIssuer = jwtSettings["Issuer"],
////            ValidAudience = jwtSettings["Audience"],

////            IssuerSigningKey = new SymmetricSecurityKey(
////                Encoding.UTF8.GetBytes(
////                    jwtSettings["Key"] ??
////                    throw new InvalidOperationException("JWT Key is missing.")
////                )
////            )
////        };
////    });

////// FILE UPLOAD
////builder.Services.Configure<FormOptions>(options =>
////{
////    options.MultipartBodyLengthLimit = 100 * 1024 * 1024;
////    options.ValueLengthLimit = int.MaxValue;
////    options.MultipartHeadersLengthLimit = int.MaxValue;
////});

////// KESTREL
////builder.WebHost.ConfigureKestrel(options =>
////{
////    options.Limits.MaxRequestBodySize = 100 * 1024 * 1024;
////    options.Limits.MinRequestBodyDataRate = null;
////    options.Limits.MinResponseDataRate = null;
////});

////builder.WebHost.UseUrls("http://0.0.0.0:5058");
////// CONTROLLERS
////builder.Services.AddControllers();

////// SWAGGER
////builder.Services.AddEndpointsApiExplorer();
////builder.Services.AddSwaggerGen();

////// DATABASE
////builder.Services.AddDbContext<HouseofTutorContext>(options =>
////{
////    options.UseSqlServer(
////        builder.Configuration.GetConnectionString("dbcs")
////    );
////});

////// CORS
////builder.Services.AddCors(options =>
////{
////    options.AddPolicy("AllowFlutter", policy =>
////    {
////        policy
////            .AllowAnyOrigin()
////            .AllowAnyMethod()
////            .AllowAnyHeader();
////    });
////});

////// SERVICES
////builder.Services.AddHttpClient<GeoService>();
////builder.Services.AddScoped<CourseLeaveService>();
////builder.Services.AddScoped<NotificationService>();
////builder.Services.AddHostedService<UpcomingClassNotificationService>();
////builder.Services.AddHostedService<TutorRequestQueueService>();
////builder.Services.AddHostedService<ClassReminderService>();

////// BUILD
////var app = builder.Build();

////app.UseStaticFiles();

////if (app.Environment.IsDevelopment())
////{
////    app.UseSwagger();
////    app.UseSwaggerUI();
////}

////app.UseRouting();

////app.UseCors("AllowFlutter");

////app.UseAuthentication();
////app.UseMiddleware<AccountStatusMiddleware>();
////app.UseAuthorization();

////app.MapControllers();

////app.Run();