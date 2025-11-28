# 📡 API Reference

> Basketball Analytics Platform - REST API Documentation

**Base URL**: `https://api.example.com/v1` or `http://localhost:8000/v1`

---

## Table of Contents

- [Authentication](#authentication)
- [Matches](#matches)
- [Jobs](#jobs)
- [Events](#events)
- [Tracking](#tracking)
- [Players](#players)
- [Teams](#teams)
- [Highlights](#highlights)
- [Tactical](#tactical)
- [Admin](#admin)
- [Error Handling](#error-handling)

---

## Authentication

All protected endpoints require a Bearer token in the Authorization header.

### Register User

```http
POST /auth/register
Content-Type: application/json
```

**Request Body:**
```json
{
  "email": "user@example.com",
  "password": "securepassword123"
}
```

**Response (201 Created):**
```json
{
  "id": "550e8400-e29b-41d4-a716-446655440000",
  "email": "user@example.com",
  "role": "user",
  "credits": 0,
  "created_at": "2024-01-15T10:30:00Z"
}
```

---

### Login

```http
POST /auth/login
Content-Type: application/json
```

**Request Body:**
```json
{
  "email": "user@example.com",
  "password": "securepassword123"
}
```

**Response (200 OK):**
```json
{
  "access_token": "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9...",
  "token_type": "bearer",
  "expires_in": 900
}
```

> **Note**: Refresh token is set as HttpOnly cookie.

---

### Refresh Token

```http
POST /auth/refresh
Cookie: refresh_token=<token>
```

**Response (200 OK):**
```json
{
  "access_token": "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9...",
  "token_type": "bearer",
  "expires_in": 900
}
```

---

### Get Current User

```http
GET /auth/me
Authorization: Bearer <access_token>
```

**Response (200 OK):**
```json
{
  "id": "550e8400-e29b-41d4-a716-446655440000",
  "email": "user@example.com",
  "role": "user",
  "credits": 5,
  "plan": "basic",
  "created_at": "2024-01-15T10:30:00Z"
}
```

---

## Matches

### List Matches

```http
GET /matches
Authorization: Bearer <access_token>
```

**Query Parameters:**
| Parameter | Type | Description |
|-----------|------|-------------|
| `limit` | int | Results per page (default: 20, max: 100) |
| `offset` | int | Pagination offset |
| `status` | string | Filter by status: `pending`, `processing`, `completed`, `failed` |
| `sort` | string | Sort field: `created_at`, `name` |
| `order` | string | Sort order: `asc`, `desc` |

**Response (200 OK):**
```json
{
  "items": [
    {
      "id": "match-uuid-1",
      "name": "Lakers vs Celtics - Game 1",
      "youtube_url": "https://youtube.com/watch?v=...",
      "status": "completed",
      "duration_seconds": 7200,
      "created_at": "2024-01-15T10:30:00Z",
      "processed_at": "2024-01-15T12:45:00Z",
      "stats": {
        "total_events": 342,
        "total_shots": 168,
        "players_detected": 10
      }
    }
  ],
  "total": 45,
  "limit": 20,
  "offset": 0
}
```

---

### Get Match Details

```http
GET /matches/{match_id}
Authorization: Bearer <access_token>
```

**Response (200 OK):**
```json
{
  "id": "match-uuid-1",
  "name": "Lakers vs Celtics - Game 1",
  "youtube_url": "https://youtube.com/watch?v=...",
  "status": "completed",
  "duration_seconds": 7200,
  "created_at": "2024-01-15T10:30:00Z",
  "processed_at": "2024-01-15T12:45:00Z",
  "processing_time_seconds": 1532,
  "teams": [
    {
      "id": 1,
      "name": "Team A",
      "color_primary": "#552583",
      "players_count": 5
    },
    {
      "id": 2,
      "name": "Team B",
      "color_primary": "#007A33",
      "players_count": 5
    }
  ],
  "stats": {
    "total_frames": 432000,
    "total_events": 342,
    "events_by_type": {
      "shot_attempt": 168,
      "shot_made": 72,
      "steal": 15,
      "block": 8
    },
    "tracking_coverage": 0.95
  },
  "metadata": {
    "resolution": "1920x1080",
    "fps": 60,
    "segments": 4
  }
}
```

---

## Jobs

### Create Job

```http
POST /jobs
Authorization: Bearer <access_token>
Content-Type: application/json
```

**Request Body:**
```json
{
  "youtube_url": "https://youtube.com/watch?v=...",
  "name": "Lakers vs Celtics - Game 1",
  "priority": 0
}
```

**Response (201 Created):**
```json
{
  "id": "job-uuid-1",
  "match_id": "match-uuid-1",
  "youtube_url": "https://youtube.com/watch?v=...",
  "status": "queued",
  "priority": 0,
  "created_at": "2024-01-15T10:30:00Z",
  "estimated_duration_seconds": 1800
}
```

**Errors:**
- `402 Payment Required` - Insufficient credits
- `409 Conflict` - URL already being processed

---

### List Jobs

```http
GET /jobs
Authorization: Bearer <access_token>
```

**Query Parameters:**
| Parameter | Type | Description |
|-----------|------|-------------|
| `status` | string | Filter: `queued`, `running`, `done`, `failed` |
| `limit` | int | Results per page |
| `offset` | int | Pagination offset |

**Response (200 OK):**
```json
{
  "items": [
    {
      "id": "job-uuid-1",
      "match_id": "match-uuid-1",
      "youtube_url": "https://youtube.com/watch?v=...",
      "status": "running",
      "progress": 0.45,
      "created_at": "2024-01-15T10:30:00Z",
      "started_at": "2024-01-15T10:32:00Z"
    }
  ],
  "total": 12,
  "limit": 20,
  "offset": 0
}
```

---

### Get Job Status

```http
GET /jobs/{job_id}
Authorization: Bearer <access_token>
```

**Response (200 OK):**
```json
{
  "id": "job-uuid-1",
  "match_id": "match-uuid-1",
  "youtube_url": "https://youtube.com/watch?v=...",
  "status": "done",
  "progress": 1.0,
  "created_at": "2024-01-15T10:30:00Z",
  "started_at": "2024-01-15T10:32:00Z",
  "finished_at": "2024-01-15T11:05:00Z",
  "gpu_runtime_seconds": 1872,
  "total_runtime_seconds": 2100,
  "cost_estimate": 1.30,
  "stages": {
    "download": "completed",
    "detection": "completed",
    "tracking": "completed",
    "events": "completed",
    "highlights": "completed"
  }
}
```

---

### Cancel Job

```http
DELETE /jobs/{job_id}
Authorization: Bearer <access_token>
```

**Response (200 OK):**
```json
{
  "id": "job-uuid-1",
  "status": "cancelled",
  "credits_refunded": 1
}
```

---

## Events

### Get Match Events

```http
GET /matches/{match_id}/events
Authorization: Bearer <access_token>
```

**Query Parameters:**
| Parameter | Type | Description |
|-----------|------|-------------|
| `type` | string | Filter by event type |
| `team_id` | int | Filter by team |
| `player_id` | uuid | Filter by player |
| `zone_id` | string | Filter by court zone |
| `min_confidence` | float | Minimum confidence threshold |
| `start_time` | float | Start timestamp (seconds) |
| `end_time` | float | End timestamp (seconds) |
| `limit` | int | Results per page |
| `offset` | int | Pagination offset |

**Response (200 OK):**
```json
{
  "items": [
    {
      "id": "event-uuid-1",
      "match_id": "match-uuid-1",
      "type": "three_pt",
      "subtype": "shot_made",
      "timestamp": 125.5,
      "frame_idx": 7530,
      "player_id": "player-uuid-1",
      "team_id": 1,
      "zone_id": "corner_3_left",
      "court_x": 2.5,
      "court_y": 0.8,
      "confidence": 0.92,
      "metadata": {
        "defender_distance": 1.2,
        "shot_clock": 8.5
      }
    }
  ],
  "total": 168,
  "limit": 50,
  "offset": 0,
  "aggregations": {
    "by_type": {
      "shot_attempt": 168,
      "shot_made": 72,
      "three_pt": 45,
      "two_pt": 123
    }
  }
}
```

---

### Event Types Reference

| Type | Description |
|------|-------------|
| `shot_attempt` | Any shot attempt |
| `shot_made` | Successful basket |
| `shot_missed` | Missed shot |
| `two_pt` | Two-point attempt |
| `three_pt` | Three-point attempt |
| `free_throw` | Free throw attempt |
| `fast_break` | Fast break play |
| `layup_dunk` | Layup or dunk |
| `and_one` | And-one foul drawn |
| `putback` | Offensive rebound score |
| `steal` | Defensive steal |
| `block` | Shot block |
| `def_rebound` | Defensive rebound |
| `off_rebound` | Offensive rebound |
| `turnover` | Turnover |
| `assist` | Assist |
| `foul` | Foul committed |
| `whistle` | Referee whistle |

---

## Tracking

### Get Match Tracking Data

```http
GET /matches/{match_id}/tracking
Authorization: Bearer <access_token>
```

**Query Parameters:**
| Parameter | Type | Description |
|-----------|------|-------------|
| `start_frame` | int | Start frame index |
| `end_frame` | int | End frame index |
| `start_time` | float | Start timestamp |
| `end_time` | float | End timestamp |
| `track_ids` | string | Comma-separated track IDs |
| `sample_rate` | int | Return every Nth frame (default: 1) |

**Response (200 OK):**
```json
{
  "match_id": "match-uuid-1",
  "frame_range": {
    "start": 0,
    "end": 1800
  },
  "frames": [
    {
      "frame_idx": 0,
      "timestamp": 0.0,
      "tracks": [
        {
          "track_id": 1,
          "class": "player",
          "team_id": 1,
          "player_id": "player-uuid-1",
          "jersey_number": 23,
          "bbox": [120.5, 340.2, 85.0, 180.0],
          "court_x": 5.2,
          "court_y": 3.8,
          "confidence": 0.95,
          "is_possessor": false
        },
        {
          "track_id": 11,
          "class": "ball",
          "bbox": [450.2, 280.5, 25.0, 25.0],
          "court_x": 8.1,
          "court_y": 4.2,
          "confidence": 0.88,
          "state": "airborne"
        }
      ],
      "scene_quality": 0.92,
      "homography_confidence": 0.95
    }
  ],
  "total_frames": 1800
}
```

---

### Get Player Track

```http
GET /players/{player_id}/tracks
Authorization: Bearer <access_token>
```

**Query Parameters:**
| Parameter | Type | Description |
|-----------|------|-------------|
| `match_id` | uuid | Filter by match |
| `sample_rate` | int | Downsample factor |

**Response (200 OK):**
```json
{
  "player_id": "player-uuid-1",
  "matches": [
    {
      "match_id": "match-uuid-1",
      "track_id": 1,
      "jersey_number": 23,
      "team_id": 1,
      "total_frames": 42000,
      "coverage": 0.97,
      "trajectory": [
        {"t": 0.0, "x": 5.2, "y": 3.8},
        {"t": 0.5, "x": 5.8, "y": 4.1}
      ],
      "heatmap_data": {
        "resolution": [28, 15],
        "values": [[...]]
      }
    }
  ]
}
```

---

## Players

### Get Match Players

```http
GET /matches/{match_id}/players
Authorization: Bearer <access_token>
```

**Response (200 OK):**
```json
{
  "items": [
    {
      "id": "player-uuid-1",
      "match_id": "match-uuid-1",
      "track_id": 1,
      "team_id": 1,
      "jersey_number": 23,
      "jersey_confidence": 0.95,
      "frames_detected": 42000,
      "coverage": 0.97,
      "stats": {
        "distance_meters": 4523.5,
        "avg_speed_ms": 2.1,
        "max_speed_ms": 8.5,
        "possession_time_seconds": 180.5
      }
    }
  ],
  "total": 10
}
```

---

### Get Player Zone Stats

```http
GET /players/{player_id}/zone-stats
Authorization: Bearer <access_token>
```

**Query Parameters:**
| Parameter | Type | Description |
|-----------|------|-------------|
| `match_id` | uuid | Filter by match |
| `match_ids` | string | Comma-separated match IDs |

**Response (200 OK):**
```json
{
  "player_id": "player-uuid-1",
  "zones": [
    {
      "zone_id": "paint",
      "fga": 25,
      "fgm": 18,
      "fg_pct": 0.72,
      "avg_shot_distance": 1.2
    },
    {
      "zone_id": "corner_3_left",
      "fga": 8,
      "fgm": 3,
      "fg_pct": 0.375,
      "avg_shot_distance": 7.1
    }
  ],
  "totals": {
    "fga": 85,
    "fgm": 42,
    "fg_pct": 0.494
  }
}
```

---

## Teams

### Get Match Teams

```http
GET /matches/{match_id}/teams
Authorization: Bearer <access_token>
```

**Response (200 OK):**
```json
{
  "items": [
    {
      "id": 1,
      "match_id": "match-uuid-1",
      "name": "Team A",
      "color_primary": "#552583",
      "color_secondary": "#FDB927",
      "players": [
        {
          "id": "player-uuid-1",
          "jersey_number": 23
        }
      ],
      "stats": {
        "possession_pct": 0.52,
        "fga": 85,
        "fgm": 42,
        "fg_pct": 0.494,
        "three_pt_pct": 0.38,
        "fast_break_points": 12
      }
    }
  ]
}
```

---

### Get Team Zone Stats

```http
GET /teams/{team_id}/zone-stats
Authorization: Bearer <access_token>
```

**Response (200 OK):**
```json
{
  "team_id": 1,
  "match_id": "match-uuid-1",
  "zones": [
    {
      "zone_id": "paint",
      "fga": 45,
      "fgm": 28,
      "fg_pct": 0.622
    },
    {
      "zone_id": "three_pt",
      "fga": 40,
      "fgm": 15,
      "fg_pct": 0.375
    }
  ],
  "shot_chart": {
    "points": [
      {"x": 2.5, "y": 1.2, "made": true, "type": "three_pt"},
      {"x": 0.5, "y": 4.2, "made": false, "type": "two_pt"}
    ]
  }
}
```

---

## Highlights

### Get Match Highlights

```http
GET /matches/{match_id}/highlights
Authorization: Bearer <access_token>
```

**Query Parameters:**
| Parameter | Type | Description |
|-----------|------|-------------|
| `min_score` | float | Minimum highlight score |
| `limit` | int | Max highlights to return |
| `type` | string | Filter by highlight reason |

**Response (200 OK):**
```json
{
  "items": [
    {
      "id": "highlight-uuid-1",
      "match_id": "match-uuid-1",
      "start_ts": 1245.5,
      "end_ts": 1255.2,
      "duration_seconds": 9.7,
      "score": 8.5,
      "reason": "clutch_three_pointer",
      "events": [
        {
          "type": "three_pt",
          "subtype": "shot_made",
          "player_id": "player-uuid-1"
        }
      ],
      "metadata": {
        "score_differential": 2,
        "game_time_remaining": 45.2,
        "crowd_noise_level": 0.85
      },
      "thumbnail_url": "/highlights/highlight-uuid-1/thumb.jpg",
      "video_url": "/highlights/highlight-uuid-1/clip.mp4"
    }
  ],
  "total": 25
}
```

---

## Tactical

### Get Match Tactical Events

```http
GET /matches/{match_id}/tactical
Authorization: Bearer <access_token>
```

**Query Parameters:**
| Parameter | Type | Description |
|-----------|------|-------------|
| `set_type` | string | Filter: `pnr`, `horns`, `iso`, `press`, `ato` |
| `team_id` | int | Filter by team |
| `result` | string | Filter: `score`, `turnover`, `foul` |

**Response (200 OK):**
```json
{
  "items": [
    {
      "id": "tactical-uuid-1",
      "match_id": "match-uuid-1",
      "set_type": "pick_and_roll",
      "start_ts": 125.5,
      "end_ts": 132.8,
      "team_id": 1,
      "result": "score",
      "defensive_formation": "drop",
      "players": {
        "ball_handler": "player-uuid-1",
        "screener": "player-uuid-2",
        "roller": "player-uuid-2"
      },
      "confidence": 0.88
    }
  ],
  "total": 45,
  "summary": {
    "pnr_frequency": 0.35,
    "pnr_efficiency": 1.12,
    "iso_frequency": 0.15,
    "ato_efficiency": 1.25
  }
}
```

---

### Get Team Tactical Stats

```http
GET /teams/{team_id}/tactical-stats
Authorization: Bearer <access_token>
```

**Response (200 OK):**
```json
{
  "team_id": 1,
  "matches_analyzed": 10,
  "set_frequencies": {
    "pick_and_roll": 0.35,
    "horns": 0.15,
    "iso": 0.12,
    "motion": 0.25,
    "ato": 0.08,
    "press_break": 0.05
  },
  "set_efficiency": {
    "pick_and_roll": {
      "ppp": 1.12,
      "score_pct": 0.45,
      "turnover_pct": 0.08
    },
    "ato": {
      "ppp": 1.25,
      "score_pct": 0.52,
      "turnover_pct": 0.05
    }
  },
  "defensive_tendencies": {
    "pnr_coverage": {
      "drop": 0.65,
      "hedge": 0.20,
      "switch": 0.15
    }
  }
}
```

---

## Admin

> Admin endpoints require `role: admin`

### List Users (Admin)

```http
GET /admin/users
Authorization: Bearer <admin_token>
```

**Response (200 OK):**
```json
{
  "items": [
    {
      "id": "user-uuid-1",
      "email": "user@example.com",
      "role": "user",
      "credits": 5,
      "plan": "basic",
      "jobs_count": 12,
      "created_at": "2024-01-15T10:30:00Z"
    }
  ],
  "total": 150
}
```

---

### Update User Credits (Admin)

```http
PATCH /admin/users/{user_id}/credits
Authorization: Bearer <admin_token>
Content-Type: application/json
```

**Request Body:**
```json
{
  "credits_delta": 10,
  "reason": "Promotional credit"
}
```

**Response (200 OK):**
```json
{
  "id": "user-uuid-1",
  "credits": 15,
  "credits_history": [
    {
      "delta": 10,
      "reason": "Promotional credit",
      "admin_id": "admin-uuid-1",
      "created_at": "2024-01-15T12:00:00Z"
    }
  ]
}
```

---

### Get System Stats (Admin)

```http
GET /admin/stats
Authorization: Bearer <admin_token>
```

**Response (200 OK):**
```json
{
  "users": {
    "total": 150,
    "active_today": 25,
    "new_this_week": 12
  },
  "jobs": {
    "total": 1250,
    "queued": 3,
    "running": 1,
    "completed_today": 15,
    "avg_duration_seconds": 1850
  },
  "costs": {
    "total_gpu_hours": 520.5,
    "avg_cost_per_match": 1.35
  },
  "system": {
    "gpu_utilization": 0.45,
    "disk_usage_pct": 0.62,
    "redis_memory_mb": 2048
  }
}
```

---

## Error Handling

### Error Response Format

```json
{
  "error": {
    "code": "VALIDATION_ERROR",
    "message": "Invalid request parameters",
    "details": [
      {
        "field": "youtube_url",
        "message": "Invalid YouTube URL format"
      }
    ]
  },
  "request_id": "req-uuid-123"
}
```

### Error Codes

| HTTP Status | Code | Description |
|-------------|------|-------------|
| 400 | `VALIDATION_ERROR` | Invalid request parameters |
| 401 | `UNAUTHORIZED` | Missing or invalid token |
| 402 | `INSUFFICIENT_CREDITS` | Not enough credits for operation |
| 403 | `FORBIDDEN` | Insufficient permissions |
| 404 | `NOT_FOUND` | Resource not found |
| 409 | `CONFLICT` | Resource conflict (e.g., duplicate URL) |
| 422 | `PROCESSING_ERROR` | Unable to process request |
| 429 | `RATE_LIMITED` | Too many requests |
| 500 | `INTERNAL_ERROR` | Server error |

---

## Rate Limits

| Endpoint Category | Limit |
|-------------------|-------|
| Authentication | 10 req/min |
| Read operations | 100 req/min |
| Write operations | 30 req/min |
| Job creation | 5 req/min |
| Admin endpoints | 60 req/min |

Rate limit headers:
```
X-RateLimit-Limit: 100
X-RateLimit-Remaining: 95
X-RateLimit-Reset: 1705320000
```

---

## Webhooks (Future)

> Webhook support planned for future releases

```json
{
  "event": "job.completed",
  "timestamp": "2024-01-15T12:00:00Z",
  "data": {
    "job_id": "job-uuid-1",
    "match_id": "match-uuid-1",
    "status": "done"
  }
}
```

---

## SDK Examples

### Python

```python
import requests

class BasketballAnalyticsClient:
    def __init__(self, base_url: str, api_key: str):
        self.base_url = base_url
        self.session = requests.Session()
        self.session.headers["Authorization"] = f"Bearer {api_key}"
    
    def create_job(self, youtube_url: str, name: str) -> dict:
        response = self.session.post(
            f"{self.base_url}/v1/jobs",
            json={"youtube_url": youtube_url, "name": name}
        )
        response.raise_for_status()
        return response.json()
    
    def get_events(self, match_id: str, event_type: str = None) -> dict:
        params = {}
        if event_type:
            params["type"] = event_type
        response = self.session.get(
            f"{self.base_url}/v1/matches/{match_id}/events",
            params=params
        )
        response.raise_for_status()
        return response.json()

# Usage
client = BasketballAnalyticsClient("https://api.example.com", "your-token")
job = client.create_job("https://youtube.com/watch?v=...", "Game 1")
events = client.get_events(job["match_id"], event_type="three_pt")
```

### JavaScript

```javascript
class BasketballAnalyticsClient {
  constructor(baseUrl, apiKey) {
    this.baseUrl = baseUrl;
    this.apiKey = apiKey;
  }

  async request(path, options = {}) {
    const response = await fetch(`${this.baseUrl}${path}`, {
      ...options,
      headers: {
        'Authorization': `Bearer ${this.apiKey}`,
        'Content-Type': 'application/json',
        ...options.headers,
      },
    });
    if (!response.ok) {
      throw new Error(`API Error: ${response.status}`);
    }
    return response.json();
  }

  createJob(youtubeUrl, name) {
    return this.request('/v1/jobs', {
      method: 'POST',
      body: JSON.stringify({ youtube_url: youtubeUrl, name }),
    });
  }

  getEvents(matchId, params = {}) {
    const query = new URLSearchParams(params).toString();
    return this.request(`/v1/matches/${matchId}/events?${query}`);
  }
}

// Usage
const client = new BasketballAnalyticsClient('https://api.example.com', 'your-token');
const job = await client.createJob('https://youtube.com/watch?v=...', 'Game 1');
const events = await client.getEvents(job.match_id, { type: 'three_pt' });
```

---

## OpenAPI Specification

Full OpenAPI 3.0 specification available at:
- **JSON**: `/openapi.json`
- **YAML**: `/openapi.yaml`
- **Interactive Docs**: `/docs` (Swagger UI)
- **ReDoc**: `/redoc`

