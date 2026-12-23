# ER diagram

TrekBase has 12 tables: 10 for things in the business and 2 junction tables (`route_huts`, `guide_languages`) for the many-to-many relationships.

```mermaid
erDiagram
    regions   ||--o{ routes          : "contains"
    routes    ||--o{ route_huts      : "is split into nights"
    huts      ||--o{ route_huts      : "hosts"
    routes    ||--o{ treks           : "is scheduled as"
    guides    ||--o{ treks           : "leads"
    guides    |o--o{ guides          : "mentors"
    guides    ||--o{ guide_languages : "speaks"
    languages ||--o{ guide_languages : "is spoken by"
    treks     ||--o{ bookings        : "receives"
    customers ||--o{ bookings        : "makes"
    bookings  ||--o{ payments        : "is paid by"
    bookings  ||--o| reviews         : "gets"

    regions {
        int  region_id PK
        text name      UK
    }
    routes {
        int     route_id       PK
        int     region_id      FK
        text    name           UK
        text    difficulty     "easy, moderate, hard, expert"
        int     duration_days  "at least 1"
        numeric distance_km    "above 0"
        int     max_altitude_m "above 0"
        text    description    "optional"
    }
    huts {
        int  hut_id     PK
        text name       UK
        int  altitude_m "above 0"
        int  beds       "above 0"
    }
    route_huts {
        int route_id     PK, FK
        int night_number PK "1, 2, 3, ..."
        int hut_id       FK
    }
    guides {
        int     guide_id            PK
        text    full_name
        text    phone               UK
        text    email               UK
        text    certification_level "assistant, guide, senior, master"
        date    hire_date
        boolean is_active           "default true"
        int     mentor_id           FK "optional, another guide"
    }
    languages {
        int  language_id PK
        text name        UK
    }
    guide_languages {
        int guide_id    PK, FK
        int language_id PK, FK
    }
    customers {
        int  customer_id   PK
        text full_name
        text email         UK "lower case"
        text phone
        text country       "optional"
        date date_of_birth "optional"
    }
    treks {
        int     trek_id          PK
        int     route_id         FK
        int     guide_id         FK "unique with start_date"
        date    start_date       "unique with guide_id"
        numeric price_per_person "above 0"
        int     capacity         "above 0"
    }
    bookings {
        int         booking_id   PK
        int         trek_id      FK
        int         customer_id  FK
        int         group_size   "above 0"
        numeric     agreed_price "price per person when booked"
        text        status       "pending, confirmed, cancelled, completed"
        timestamptz booked_at    "default now"
    }
    payments {
        int         payment_id PK
        int         booking_id FK
        numeric     amount     "above 0"
        text        method     "cash, card, transfer"
        timestamptz paid_at    "default now"
    }
    reviews {
        int         booking_id PK, FK
        int         rating     "1 to 5"
        text        comment    "optional"
        timestamptz created_at "default now"
    }
```

PK = primary key, FK = foreign key, UK = unique. Every column is `NOT NULL` unless marked optional.

## How to read the lines

| Symbol | Meaning |
|---|---|
| `\|\|` | exactly one |
| `\|o` or `o\|` | zero or one |
| `o{` | zero or many |

## Relationships

| Relationship | Type | Foreign key | ON DELETE | Why |
|---|---|---|---|---|
| region – routes | 1:N | `routes.region_id` | RESTRICT | A region that has routes must stay |
| route – huts | M:N | `route_huts` | CASCADE from route, RESTRICT from hut | An itinerary means nothing without its route, but a hut in use must stay |
| route – treks | 1:N | `treks.route_id` | RESTRICT | Keeps the history of departures |
| guide – treks | 1:N | `treks.guide_id` | RESTRICT | Keeps the history. A guide who leaves gets `is_active = false` |
| guide – guide (mentor) | 1:N, self | `guides.mentor_id` | SET NULL | If a mentor is deleted, the student guide stays |
| guide – languages | M:N | `guide_languages` | CASCADE from guide, RESTRICT from language | The list belongs to the guide |
| trek – bookings | 1:N | `bookings.trek_id` | RESTRICT | A trek with bookings must not vanish |
| customer – bookings | 1:N | `bookings.customer_id` | RESTRICT | Keeps booking history |
| booking – payments | 1:N | `payments.booking_id` | RESTRICT | Money records must never disappear silently |
| booking – review | 1:1 (optional) | `reviews.booking_id` | CASCADE | A review means nothing without its booking |

The 1:1 works because `reviews.booking_id` is both the primary key and the foreign key, so one booking can have only one review.

## Business rules

| Rule | Enforced by |
|---|---|
| A trek is never overbooked | A trigger on `bookings` locks the trek row, adds up the group sizes and rejects a booking that does not fit. The app also locks the trek with `SELECT ... FOR UPDATE` first, so it can show a friendly message |
| Capacity cannot be lowered below the places already taken | A trigger on `treks` |
| A guide cannot lead two treks starting on the same date | `UNIQUE (guide_id, start_date)` |
| Rating is 1 to 5 | `CHECK` |
| Prices, amounts, group sizes, capacity are positive | `CHECK (... > 0)` |
| The end date is not before the start date | The end date is calculated as `start_date + duration_days - 1`, and `CHECK (duration_days >= 1)` means it can never be earlier |
| Emails are unique | `UNIQUE`, plus `CHECK (email = lower(email))` so `Ali@x.kg` and `ali@x.kg` cannot both exist |
| Cancelling frees places | Free places are always calculated, never stored. Cancelled bookings are not counted |
| At most one review per booking | `reviews.booking_id` is the primary key |
| Only completed bookings are reviewed | A trigger on `reviews` |
| A guide is not their own mentor | `CHECK (mentor_id <> guide_id)` |

Taken places = the sum of `group_size` for every booking that is not cancelled. Completed bookings count too, because those people used their places.

## Known limits

- The guide rule compares start dates only, as the brief says. Two treks of one guide could still overlap in the middle.
- The overbooking trigger is safe at PostgreSQL's default isolation level (`READ COMMITTED`), which the app uses. At `REPEATABLE READ` it counts from an old snapshot and a race can overbook a trek, see `transactions/isolation_demo.md`.
- The database does not check that `night_number` fits the route's length, or that mentors never form a circle.
- Refunds are not modelled. Payments of cancelled bookings stay in the table, and revenue reports leave them out.
- The review trigger checks the status when a review is written. Changing a reviewed booking's status later is not blocked.
- All prices are in US dollars. The database has no currency column.
