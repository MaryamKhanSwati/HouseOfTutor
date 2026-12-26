using HouseofTutorAPI.Models;
using HouseofTutorAPI.Services;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;

namespace HouseofTutorAPI.Controllers
{
    [Route("api/[controller]")]
    [ApiController]
    [Authorize(Roles = "Admin")]
    public class TopicController : ControllerBase
    {
        private readonly HouseofTutorContext db;
        public TopicController(HouseofTutorContext _db) => db = _db;

        [HttpGet("course/{courseId}")]
        public async Task<IActionResult> GetTopics(int courseId)
        {
            var course = await db.Courses.FirstOrDefaultAsync(c => c.CourseId == courseId);
            if (course == null) return NotFound(new { message = "Subject not found." });

            var topics = await db.CourseTopics.Where(t => t.CourseId == courseId)
                .OrderBy(t => t.TopicOrder).ThenBy(t => t.TopicId)
                .Select(t => new
                {
                    t.TopicId,
                    t.TopicName,
                    t.Description,
                    t.TopicOrder,
                    t.Status,
                    InUse = db.GroupClassTopics.Any(x => x.TopicId == t.TopicId)
                            || db.MakeupClassTopics.Any(x => x.TopicId == t.TopicId)
                })
                .ToListAsync();

            return Ok(new { courseId, course.CourseTitle, topics });
        }

        [HttpPost("course/{courseId}")]
        public async Task<IActionResult> AddTopics(int courseId, [FromBody] AddTopicsDto dto)
        {
            if (!await db.Courses.AnyAsync(c => c.CourseId == courseId))
                return NotFound(new { message = "Subject not found." });

            var error = TopicWriter.Validate(dto.Topics);
            if (error != null) return BadRequest(new { message = error });

            int added = await TopicWriter.Add(db, courseId, dto.Topics);
            if (added == 0)
                return Conflict(new { message = "Enter a topic name that this subject does not already have." });

            await db.SaveChangesAsync();
            return Ok(new { message = $"{added} topic(s) added.", added });
        }

        [HttpPut("{topicId}")]
        public async Task<IActionResult> UpdateTopic(int topicId, [FromBody] UpdateTopicDto dto)
        {
            var topic = await db.CourseTopics.FirstOrDefaultAsync(t => t.TopicId == topicId);
            if (topic == null) return NotFound(new { message = "Topic not found." });

            if (string.IsNullOrWhiteSpace(dto.TopicName))
                return BadRequest(new { message = "Topic name is required." });
            var error = TopicWriter.Validate(new()
                { new TopicInputDto { TopicName = dto.TopicName, Description = dto.Description } });
            if (error != null) return BadRequest(new { message = error });

            string name = dto.TopicName.Trim();
            if (await db.CourseTopics.AnyAsync(t => t.CourseId == topic.CourseId &&
                    t.TopicId != topicId && t.TopicName.ToLower() == name.ToLower()))
                return Conflict(new { message = "Another topic of this subject already has that name." });

            if (dto.Status != null)
            {
                if (dto.Status != "Active" && dto.Status != "Inactive")
                    return BadRequest(new { message = "Status must be Active or Inactive." });
                topic.Status = dto.Status;
            }

            topic.TopicName = name;
            topic.Description = string.IsNullOrWhiteSpace(dto.Description) ? null : dto.Description.Trim();
            topic.TopicOrder = dto.TopicOrder ?? topic.TopicOrder;
            await db.SaveChangesAsync();
            return Ok(new { message = "Topic updated." });
        }

        [HttpDelete("{topicId}")]
        public async Task<IActionResult> DeleteTopic(int topicId)
        {
            var topic = await db.CourseTopics.FirstOrDefaultAsync(t => t.TopicId == topicId);
            if (topic == null) return NotFound(new { message = "Topic not found." });

            bool used = await db.GroupClassTopics.AnyAsync(x => x.TopicId == topicId)
                        || await db.IndividualClassTopics.AnyAsync(x => x.TopicId == topicId)
                        || await db.MakeupClassTopics.AnyAsync(x => x.TopicId == topicId)
                        || await db.AssessmentTopics.AnyAsync(x => x.TopicId == topicId);
            if (used)
            {
                // Class history refers to it, so keep the row and hide it from new classes.
                topic.Status = "Inactive";
                await db.SaveChangesAsync();
                return Ok(new
                {
                    message = "This topic is part of class records, so it was deactivated instead of deleted.",
                    deactivated = true
                });
            }

            db.CourseTopics.Remove(topic);
            await db.SaveChangesAsync();
            return Ok(new { message = "Topic deleted.", deactivated = false });
        }
    }
}