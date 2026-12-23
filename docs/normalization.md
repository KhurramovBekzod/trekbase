# Normalization

The goal is to store every fact once. If a fact is stored twice, the two copies can disagree.

`A → B` means "A determines B": if you know A, there is only one possible B.

## Starting point: one big table

Imagine the company kept one spreadsheet:

| customer | email | phones | route | region | days | guide | guide_languages | start_date | huts | group | payments |
|---|---|---|---|---|---|---|---|---|---|---|---|
| Aida Asanova | aida@example.com | 0700..., 0555... | Ala-Kul Loop | Issyk-Kul | 4 | Bakyt Osmonov | Kyrgyz, English | 2027-07-03 | Sirota, Altyn-Arashan | 2 | 200 card, 300 cash |

It causes three kinds of problems:

- **Update:** changing the length of Ala-Kul Loop means editing every booking of it.
- **Insert:** a new route cannot be saved until someone books it.
- **Delete:** deleting the only booking of a route also deletes the route.

## 1NF: one value per cell, and a primary key

Cells like `Kyrgyz, English` hold lists. Each list becomes rows in its own table:

| List | Becomes |
|---|---|
| guide_languages | `guide_languages`, one row per guide and language |
| huts | `route_huts`, one row per route and night |
| payments | `payments`, one row per payment |
| phones | One contact phone per customer, because the company needs only one |

`full_name` is one column because the system always uses the name as a whole and never searches by surname alone.

## 2NF: no column depends on only part of a composite key

Only tables with a composite key can break 2NF. There are two:

| Table | Key | Other columns | Check |
|---|---|---|---|
| `route_huts` | (`route_id`, `night_number`) | `hut_id` | You need both the route and the night to know the hut |
| `guide_languages` | (`guide_id`, `language_id`) | none | Nothing can break the rule |

If `route_huts` also held `hut_altitude`, it would depend on `hut_id` and not on the key. That is why altitude is in `huts`.

## 3NF: no column depends on another non-key column

| Table | Dependencies | Note |
|---|---|---|
| `regions` | `region_id → name` | |
| `routes` | `route_id → region_id, name, difficulty, duration_days, distance_km, max_altitude_m, description` | The region name is in `regions` |
| `huts` | `hut_id → name, altitude_m, beds` | |
| `route_huts` | `(route_id, night_number) → hut_id` | |
| `guides` | `guide_id → full_name, phone, email, certification_level, hire_date, is_active, mentor_id` | The mentor's name is found by a self join |
| `languages` | `language_id → name` | |
| `guide_languages` | only the key | |
| `customers` | `customer_id → full_name, email, phone, country, date_of_birth` | Age is calculated from the date of birth |
| `treks` | `trek_id → route_id, guide_id, start_date, price_per_person, capacity` | The end date is not stored, see below |
| `bookings` | `booking_id → trek_id, customer_id, group_size, agreed_price, status, booked_at` | The total is not stored |
| `payments` | `payment_id → booking_id, amount, method, paid_at` | |
| `reviews` | `booking_id → rating, comment, created_at` | The customer and trek are found through the booking |

Some tables have a second candidate key: the unique names in `regions`, `routes`, `huts` and `languages`, the unique `email` and `phone` in `guides`, `email` in `customers`, and (`guide_id`, `start_date`) in `treks`. These also determine the whole row. That is allowed in 3NF, because they are keys.

## Values we calculate instead of storing

| Value | Calculated as |
|---|---|
| Trek end date | `start_date + duration_days - 1` |
| Free places | `capacity` minus the group sizes of bookings that are not cancelled |
| Booking total | `group_size * agreed_price` |
| Amount still to pay | booking total minus the sum of its payments |
| Average rating | `AVG(rating)` |

The end date is the best example of 3NF here. It depends on `start_date` and on the route's `duration_days`, not directly on the trek. If it were stored, changing the route's length would make it wrong. A view will show these values, so queries stay short.

## Is `agreed_price` a duplicate?

No. `treks.price_per_person` is the price **today**. `bookings.agreed_price` is the price **when the customer booked**. If the company raises the price later, old bookings must keep their old price. So `trek_id` does not determine `agreed_price`, and 3NF is not broken.

## Why no table for status, difficulty or payment method

They are short fixed lists with no extra information about each value, so a `CHECK` constraint is enough. If a difficulty later needed its own description or price factor, it would become a table.
