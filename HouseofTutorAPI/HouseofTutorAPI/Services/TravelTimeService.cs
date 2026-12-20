using System.Globalization;
using System.Text.Json;
using Microsoft.Extensions.Caching.Memory;

namespace HouseofTutorAPI.Services
{
    public interface ITravelTimeService
    {
        Task<Dictionary<int, TravelEstimateResult>> GetDrivingTravelEstimatesAsync(
            double originLat,
            double originLng,
            IReadOnlyList<TravelDestination> destinations,
            CancellationToken cancellationToken = default);

        Task<TravelEstimateResult> GetDrivingTravelEstimateAsync(
            double originLat,
            double originLng,
            double destLat,
            double destLng,
            CancellationToken cancellationToken = default);
    }

    public sealed record TravelDestination(int TutorId, double Latitude, double Longitude);

    public sealed class TravelEstimateResult
    {
        public double? DistanceKm { get; init; }
        public int? TravelTimeMinutes { get; init; }
        public string TravelMode { get; init; } = "driving";
        public string Status { get; init; } = "ok"; // "ok" | "location_unavailable" | "route_unavailable" | "routing_error"
        public string? Message { get; init; }
        public bool FromCache { get; init; }
    }

    public class TravelTimeService : ITravelTimeService
    {
        private const int MaxBatchDestinations = 50;
        private const int MaxFallbackConcurrency = 4;
        private const double MaxRoadSnapDistanceMeters = 50000.0;
        private static readonly TimeSpan RequestTimeout = TimeSpan.FromSeconds(8);
        private static readonly TimeSpan SuccessCacheDuration = TimeSpan.FromMinutes(30);
        private static readonly TimeSpan UnavailableCacheDuration = TimeSpan.FromMinutes(5);

        private readonly HttpClient _httpClient;
        private readonly IMemoryCache _cache;
        private readonly ILogger<TravelTimeService> _logger;
        private readonly string _osrmBaseUrl;

        public TravelTimeService(
            HttpClient httpClient,
            IMemoryCache cache,
            IConfiguration configuration,
            ILogger<TravelTimeService> logger)
        {
            _httpClient = httpClient;
            _cache = cache;
            _logger = logger;

            var configuredBaseUrl = configuration["Routing:OsrmBaseUrl"];
            _osrmBaseUrl = string.IsNullOrWhiteSpace(configuredBaseUrl)
                ? "https://router.project-osrm.org"
                : configuredBaseUrl.Trim().TrimEnd('/');

            if (!_httpClient.DefaultRequestHeaders.UserAgent.Any())
            {
                _httpClient.DefaultRequestHeaders.UserAgent.ParseAdd("HouseOfTutorApp/1.0");
            }
        }

        public static bool IsValidCoordinate(double? lat, double? lng)
        {
            if (!lat.HasValue || !lng.HasValue)
            {
                return false;
            }

            double latVal = lat.Value;
            double lngVal = lng.Value;

            if (double.IsNaN(latVal) ||
                double.IsNaN(lngVal) ||
                double.IsInfinity(latVal) ||
                double.IsInfinity(lngVal))
            {
                return false;
            }

            if (latVal < -90 || latVal > 90 || lngVal < -180 || lngVal > 180)
            {
                return false;
            }

            // (0, 0) is treated as an unset / placeholder coordinate.
            if (Math.Abs(latVal) < 1e-6 && Math.Abs(lngVal) < 1e-6)
            {
                return false;
            }

            return true;
        }

        public async Task<TravelEstimateResult> GetDrivingTravelEstimateAsync(
            double originLat,
            double originLng,
            double destLat,
            double destLng,
            CancellationToken cancellationToken = default)
        {
            if (!IsValidCoordinate(originLat, originLng) || !IsValidCoordinate(destLat, destLng))
            {
                return new TravelEstimateResult
                {
                    Status = "location_unavailable",
                    Message = "Location coordinates are unavailable."
                };
            }

            var results = await GetDrivingTravelEstimatesAsync(
                originLat,
                originLng,
                new[] { new TravelDestination(0, destLat, destLng) },
                cancellationToken);

            return results.TryGetValue(0, out var result)
                ? result
                : new TravelEstimateResult
                {
                    Status = "routing_error",
                    Message = "Unable to calculate road travel time right now."
                };
        }

        public async Task<Dictionary<int, TravelEstimateResult>> GetDrivingTravelEstimatesAsync(
            double originLat,
            double originLng,
            IReadOnlyList<TravelDestination> destinations,
            CancellationToken cancellationToken = default)
        {
            var results = new Dictionary<int, TravelEstimateResult>();

            if (destinations == null || destinations.Count == 0)
            {
                return results;
            }

            if (!IsValidCoordinate(originLat, originLng))
            {
                foreach (var destination in destinations)
                {
                    results[destination.TutorId] = new TravelEstimateResult
                    {
                        Status = "location_unavailable",
                        Message = "Student location is unavailable."
                    };
                }

                return results;
            }

            var uniqueCoordEntries = new Dictionary<string, (double Lat, double Lng, List<int> TutorIds)>();

            foreach (var destination in destinations)
            {
                if (!IsValidCoordinate(destination.Latitude, destination.Longitude))
                {
                    results[destination.TutorId] = new TravelEstimateResult
                    {
                        Status = "location_unavailable",
                        Message = "Tutor location is unavailable."
                    };
                    continue;
                }

                string cacheKey = BuildCacheKey(originLat, originLng, destination.Latitude, destination.Longitude);

                if (_cache.TryGetValue(cacheKey, out TravelEstimateResult? cached) && cached != null)
                {
                    results[destination.TutorId] = new TravelEstimateResult
                    {
                        DistanceKm = cached.DistanceKm,
                        TravelTimeMinutes = cached.TravelTimeMinutes,
                        TravelMode = cached.TravelMode,
                        Status = cached.Status,
                        Message = cached.Message,
                        FromCache = true
                    };
                    continue;
                }

                if (!uniqueCoordEntries.TryGetValue(cacheKey, out var group))
                {
                    group = (destination.Latitude, destination.Longitude, new List<int>());
                    uniqueCoordEntries[cacheKey] = group;
                }

                group.TutorIds.Add(destination.TutorId);
            }

            if (uniqueCoordEntries.Count == 0)
            {
                return results;
            }

            var uncachedList = uniqueCoordEntries
                .Select(kvp => (CacheKey: kvp.Key, kvp.Value.Lat, kvp.Value.Lng, kvp.Value.TutorIds))
                .ToList();

            for (int offset = 0; offset < uncachedList.Count; offset += MaxBatchDestinations)
            {
                var batch = uncachedList
                    .Skip(offset)
                    .Take(MaxBatchDestinations)
                    .ToList();

                var batchResults = await QueryOsrmTableWithFallbackAsync(
                    originLat,
                    originLng,
                    batch.Select(b => (b.CacheKey, b.Lat, b.Lng)).ToList(),
                    cancellationToken);

                foreach (var item in batch)
                {
                    if (!batchResults.TryGetValue(item.CacheKey, out var estimate))
                    {
                        estimate = new TravelEstimateResult
                        {
                            Status = "routing_error",
                            Message = "Unable to calculate road travel time right now."
                        };
                    }

                    if (estimate.Status == "ok")
                    {
                        _cache.Set(item.CacheKey, estimate, SuccessCacheDuration);
                    }
                    else if (estimate.Status == "route_unavailable")
                    {
                        _cache.Set(item.CacheKey, estimate, UnavailableCacheDuration);
                    }

                    foreach (int tutorId in item.TutorIds)
                    {
                        results[tutorId] = estimate;
                    }
                }
            }

            return results;
        }

        private async Task<Dictionary<string, TravelEstimateResult>> QueryOsrmTableWithFallbackAsync(
            double originLat,
            double originLng,
            IReadOnlyList<(string CacheKey, double Lat, double Lng)> batch,
            CancellationToken cancellationToken)
        {
            var batchResults = new Dictionary<string, TravelEstimateResult>();

            // Build coordinates string: origin;dest1;dest2...
            var coords = new List<string>(batch.Count + 1)
            {
                FormatCoord(originLng, originLat)
            };

            var destIndices = new List<string>(batch.Count);

            for (int i = 0; i < batch.Count; i++)
            {
                coords.Add(FormatCoord(batch[i].Lng, batch[i].Lat));
                destIndices.Add((i + 1).ToString(CultureInfo.InvariantCulture));
            }

            string url =
                $"{_osrmBaseUrl}/table/v1/driving/{string.Join(";", coords)}" +
                $"?sources=0&destinations={string.Join(";", destIndices)}&annotations=distance,duration";

            try
            {
                using var timeoutCts = CancellationTokenSource.CreateLinkedTokenSource(cancellationToken);
                timeoutCts.CancelAfter(RequestTimeout);

                using var response = await _httpClient.GetAsync(url, timeoutCts.Token);
                string json = await response.Content.ReadAsStringAsync(timeoutCts.Token);

                if (response.IsSuccessStatusCode)
                {
                    using var doc = JsonDocument.Parse(json);
                    var root = doc.RootElement;

                    string? code = root.TryGetProperty("code", out var codeEl)
                        ? codeEl.GetString()
                        : null;

                    if (string.Equals(code, "Ok", StringComparison.OrdinalIgnoreCase))
                    {
                        bool originOnRoad = IsWaypointNearRoad(root, "sources", 0);

                        if (!originOnRoad)
                        {
                            var originUnavailable = new TravelEstimateResult
                            {
                                Status = "route_unavailable",
                                Message = "No drivable road route available from student's location."
                            };

                            foreach (var item in batch)
                            {
                                batchResults[item.CacheKey] = originUnavailable;
                            }

                            return batchResults;
                        }

                        bool hasDistances =
                            root.TryGetProperty("distances", out var distancesEl) &&
                            distancesEl.ValueKind == JsonValueKind.Array &&
                            distancesEl.GetArrayLength() > 0 &&
                            distancesEl[0].ValueKind == JsonValueKind.Array;

                        bool hasDurations =
                            root.TryGetProperty("durations", out var durationsEl) &&
                            durationsEl.ValueKind == JsonValueKind.Array &&
                            durationsEl.GetArrayLength() > 0 &&
                            durationsEl[0].ValueKind == JsonValueKind.Array;

                        if (hasDistances && hasDurations)
                        {
                            var distanceRow = distancesEl[0];
                            var durationRow = durationsEl[0];

                            for (int i = 0; i < batch.Count; i++)
                            {
                                bool destOnRoad = IsWaypointNearRoad(root, "destinations", i);
                                double? meters = TryGetNullableDouble(distanceRow, i);
                                double? seconds = TryGetNullableDouble(durationRow, i);

                                if (destOnRoad &&
                                    meters.HasValue &&
                                    seconds.HasValue &&
                                    meters.Value >= 0 &&
                                    seconds.Value >= 0)
                                {
                                    batchResults[batch[i].CacheKey] = BuildSuccessResult(meters.Value, seconds.Value);
                                }
                                else
                                {
                                    batchResults[batch[i].CacheKey] = new TravelEstimateResult
                                    {
                                        Status = "route_unavailable",
                                        Message = "No drivable road route available between student and tutor locations."
                                    };
                                }
                            }

                            return batchResults;
                        }
                    }
                    else if (IsNoRouteCode(code))
                    {
                        // One unroutable coordinate can cause table failure; fall back individually when batched.
                        if (batch.Count > 1)
                        {
                            return await QueryIndividuallyAsync(originLat, originLng, batch, cancellationToken);
                        }

                        batchResults[batch[0].CacheKey] = new TravelEstimateResult
                        {
                            Status = "route_unavailable",
                            Message = "No drivable road route available between student and tutor locations."
                        };
                        return batchResults;
                    }
                }
                else if ((int)response.StatusCode >= 400 && (int)response.StatusCode < 500 && response.StatusCode != System.Net.HttpStatusCode.TooManyRequests)
                {
                    if (TryGetOsrmCode(json, out var errorCode) && IsNoRouteCode(errorCode))
                    {
                        if (batch.Count > 1)
                        {
                            return await QueryIndividuallyAsync(originLat, originLng, batch, cancellationToken);
                        }

                        batchResults[batch[0].CacheKey] = new TravelEstimateResult
                        {
                            Status = "route_unavailable",
                            Message = "No drivable road route available between student and tutor locations."
                        };
                        return batchResults;
                    }

                    _logger.LogWarning("OSRM table API returned client error {StatusCode}: {Body}", (int)response.StatusCode, json);
                }
                else
                {
                    _logger.LogWarning("OSRM table API returned status {StatusCode}", (int)response.StatusCode);
                }
            }
            catch (OperationCanceledException ex) when (!cancellationToken.IsCancellationRequested)
            {
                _logger.LogWarning(ex, "OSRM table API request timed out.");
            }
            catch (Exception ex) when (ex is HttpRequestException || ex is JsonException)
            {
                _logger.LogWarning(ex, "OSRM table API request failed.");
            }

            var fallbackError = new TravelEstimateResult
            {
                Status = "routing_error",
                Message = "Unable to calculate road travel time right now."
            };

            foreach (var item in batch)
            {
                batchResults[item.CacheKey] = fallbackError;
            }

            return batchResults;
        }

        private async Task<Dictionary<string, TravelEstimateResult>> QueryIndividuallyAsync(
            double originLat,
            double originLng,
            IReadOnlyList<(string CacheKey, double Lat, double Lng)> batch,
            CancellationToken cancellationToken)
        {
            var results = new Dictionary<string, TravelEstimateResult>();
            using var semaphore = new SemaphoreSlim(MaxFallbackConcurrency);

            var tasks = batch.Select(async item =>
            {
                await semaphore.WaitAsync(cancellationToken);
                try
                {
                    var estimate = await QuerySingleRouteAsync(
                        originLat,
                        originLng,
                        item.Lat,
                        item.Lng,
                        cancellationToken);
                    return (item.CacheKey, Estimate: estimate);
                }
                finally
                {
                    semaphore.Release();
                }
            });

            var completed = await Task.WhenAll(tasks);

            foreach (var entry in completed)
            {
                results[entry.CacheKey] = entry.Estimate;
            }

            return results;
        }

        private async Task<TravelEstimateResult> QuerySingleRouteAsync(
            double originLat,
            double originLng,
            double destLat,
            double destLng,
            CancellationToken cancellationToken)
        {
            string url =
                $"{_osrmBaseUrl}/route/v1/driving/" +
                $"{FormatCoord(originLng, originLat)};{FormatCoord(destLng, destLat)}" +
                "?overview=false";

            try
            {
                using var timeoutCts = CancellationTokenSource.CreateLinkedTokenSource(cancellationToken);
                timeoutCts.CancelAfter(RequestTimeout);

                using var response = await _httpClient.GetAsync(url, timeoutCts.Token);
                string json = await response.Content.ReadAsStringAsync(timeoutCts.Token);

                if (response.IsSuccessStatusCode)
                {
                    using var doc = JsonDocument.Parse(json);
                    var root = doc.RootElement;

                    string? code = root.TryGetProperty("code", out var codeEl)
                        ? codeEl.GetString()
                        : null;

                    if (string.Equals(code, "Ok", StringComparison.OrdinalIgnoreCase))
                    {
                        bool originOnRoad = IsWaypointNearRoad(root, "waypoints", 0);
                        bool destOnRoad = IsWaypointNearRoad(root, "waypoints", 1);

                        if (!originOnRoad || !destOnRoad)
                        {
                            return new TravelEstimateResult
                            {
                                Status = "route_unavailable",
                                Message = "No drivable road route available between student and tutor locations."
                            };
                        }

                        if (root.TryGetProperty("routes", out var routesEl) &&
                            routesEl.ValueKind == JsonValueKind.Array &&
                            routesEl.GetArrayLength() > 0)
                        {
                            var route = routesEl[0];
                            double? meters = route.TryGetProperty("distance", out var distEl) && distEl.ValueKind == JsonValueKind.Number
                                ? distEl.GetDouble()
                                : null;
                            double? seconds = route.TryGetProperty("duration", out var durEl) && durEl.ValueKind == JsonValueKind.Number
                                ? durEl.GetDouble()
                                : null;

                            if (meters.HasValue && seconds.HasValue && meters.Value >= 0 && seconds.Value >= 0)
                            {
                                return BuildSuccessResult(meters.Value, seconds.Value);
                            }
                        }
                    }
                    else if (IsNoRouteCode(code))
                    {
                        return new TravelEstimateResult
                        {
                            Status = "route_unavailable",
                            Message = "No drivable road route available between student and tutor locations."
                        };
                    }
                }
                else if (TryGetOsrmCode(json, out var errorCode) && IsNoRouteCode(errorCode))
                {
                    return new TravelEstimateResult
                    {
                        Status = "route_unavailable",
                        Message = "No drivable road route available between student and tutor locations."
                    };
                }
            }
            catch (OperationCanceledException ex) when (!cancellationToken.IsCancellationRequested)
            {
                _logger.LogWarning(ex, "OSRM route API request timed out.");
            }
            catch (Exception ex) when (ex is HttpRequestException || ex is JsonException)
            {
                _logger.LogWarning(ex, "OSRM route API request failed.");
            }

            return new TravelEstimateResult
            {
                Status = "routing_error",
                Message = "Unable to calculate road travel time right now."
            };
        }

        private static TravelEstimateResult BuildSuccessResult(double meters, double seconds)
        {
            double distanceKm = Math.Round(meters / 1000.0, 2, MidpointRounding.AwayFromZero);
            int minutes = (meters == 0 && seconds == 0)
                ? 0
                : Math.Max(1, (int)Math.Round(seconds / 60.0, MidpointRounding.AwayFromZero));

            return new TravelEstimateResult
            {
                DistanceKm = distanceKm,
                TravelTimeMinutes = minutes,
                TravelMode = "driving",
                Status = "ok",
                Message = null,
                FromCache = false
            };
        }

        private static bool IsWaypointNearRoad(JsonElement root, string arrayPropertyName, int index)
        {
            if (!root.TryGetProperty(arrayPropertyName, out var arr) ||
                arr.ValueKind != JsonValueKind.Array ||
                index < 0 ||
                index >= arr.GetArrayLength())
            {
                return true;
            }

            var entry = arr[index];
            if (entry.ValueKind != JsonValueKind.Object)
            {
                return false;
            }

            if (entry.TryGetProperty("distance", out var snapDist) &&
                snapDist.ValueKind == JsonValueKind.Number)
            {
                return snapDist.GetDouble() <= MaxRoadSnapDistanceMeters;
            }

            return true;
        }

        private static double? TryGetNullableDouble(JsonElement array, int index)
        {
            if (index < 0 || index >= array.GetArrayLength())
            {
                return null;
            }

            var item = array[index];
            if (item.ValueKind != JsonValueKind.Number)
            {
                return null;
            }

            double val = item.GetDouble();
            return (double.IsNaN(val) || double.IsInfinity(val)) ? null : val;
        }

        private static bool TryGetOsrmCode(string json, out string? code)
        {
            code = null;
            if (string.IsNullOrWhiteSpace(json))
            {
                return false;
            }

            try
            {
                using var doc = JsonDocument.Parse(json);
                if (doc.RootElement.TryGetProperty("code", out var codeEl))
                {
                    code = codeEl.GetString();
                    return !string.IsNullOrWhiteSpace(code);
                }
            }
            catch (JsonException)
            {
            }

            return false;
        }

        private static bool IsNoRouteCode(string? code)
        {
            return string.Equals(code, "NoRoute", StringComparison.OrdinalIgnoreCase) ||
                   string.Equals(code, "NoSegment", StringComparison.OrdinalIgnoreCase);
        }

        private static string FormatCoord(double lng, double lat)
        {
            return string.Format(
                CultureInfo.InvariantCulture,
                "{0:F6},{1:F6}",
                lng,
                lat);
        }

        private static string BuildCacheKey(double originLat, double originLng, double destLat, double destLng)
        {
            return string.Format(
                CultureInfo.InvariantCulture,
                "travel:driving:{0:F5},{1:F5}->{2:F5},{3:F5}",
                originLat,
                originLng,
                destLat,
                destLng);
        }
    }
}
