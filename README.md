# Ticketing API

A JSON REST API for a local event ticketing platform — think a small-scale Eventbrite.
Built with Rails 7.2, PostgreSQL, and RSpec.

---

## Quick Start

### Prerequisites

- Ruby 3.2+
- PostgreSQL 14+
- Bundler

### Setup

```bash
git clone <repo>
cd ticketing_api

bundle install

cp .env.example .env
# Edit .env with your Postgres credentials

rails db:create db:migrate db:seed

rails server
# API available at http://localhost:3000
```

### Verify it works

```bash
# List upcoming events
curl http://localhost:3000/api/v1/events | jq

# Purchase tickets
curl -X POST http://localhost:3000/api/v1/orders \
  -H "Content-Type: application/json" \
  -d '{
    "order": {
      "customer_email": "you@example.com",
      "customer_name": "Your Name",
      "items": [
        { "ticket_type_id": 1, "quantity": 2 }
      ]
    }
  }' | jq

# Look up the order (replace TKT-XXXXXXXX with the returned confirmation number)
curl "http://localhost:3000/api/v1/orders/TKT-XXXXXXXX?email=you@example.com" | jq
```

### Run tests

```bash
rails db:create db:migrate RAILS_ENV=test
bundle exec rspec
```

---

## API Reference

### Events

| Method | Path | Description |
|--------|------|-------------|
| GET | `/api/v1/events` | List upcoming published events |
| GET | `/api/v1/events/:id` | Get a single event with ticket types |
| GET | `/api/v1/events/:event_id/ticket_types` | List active ticket types for an event |
| GET | `/api/v1/events/:event_id/ticket_types/:id` | Get a single ticket type |

**Query params for `GET /api/v1/events`:**
- `available_only=true` — only events with remaining inventory
- `page=1`, `per_page=20` — pagination (max 100 per page)

### Orders

| Method | Path | Description |
|--------|------|-------------|
| POST | `/api/v1/orders` | Purchase tickets |
| GET | `/api/v1/orders/:id` | Look up an order by id or confirmation number |

**POST /api/v1/orders — request body:**
```json
{
  "order": {
    "customer_email": "alice@example.com",
    "customer_name": "Alice Smith",
    "items": [
      { "ticket_type_id": 1, "quantity": 2 },
      { "ticket_type_id": 3, "quantity": 1 }
    ]
  }
}
```

**GET /api/v1/orders/:id:**
- `:id` accepts either a numeric id (`42`) or a confirmation number (`TKT-ABC12345`)
- Add `?email=alice@example.com` as a soft auth guard (before real auth is added)

---

## Architecture & Interesting Decisions

### 1. The Oversell Problem — Concurrency Strategy

This is the most critical part of the system. The scenario: two customers hit
"Purchase" simultaneously when only one ticket remains. Without careful design,
both can succeed and you have an angry customer.

#### What we do NOT do (and why)

**SELECT then UPDATE inside a transaction:**
```ruby
# ❌ Broken — classic TOCTOU race condition
ActiveRecord::Base.transaction do
  tt = TicketType.find(id)
  raise "Sold out" if tt.sold_count >= tt.capacity
  tt.update!(sold_count: tt.sold_count + quantity)  # race window here
end
```
Under PostgreSQL's default `READ COMMITTED` isolation, two concurrent
transactions both read `sold_count = 9`, both pass the check, and both write
`sold_count = 10`. You've oversold.

**SELECT ... FOR UPDATE (pessimistic locking):**
```ruby
# ⚠️  Works, but serialises all ticket purchases for a given event
tt = TicketType.lock("FOR UPDATE").find(id)
```
This prevents oversells but creates a queue — every concurrent purchase for
the same ticket type blocks until the lock is released. Under high load this
produces lock contention, slower response times, and potential deadlocks if you
lock multiple rows in different orders.

#### What we DO: Atomic UPDATE with a capacity guard

```ruby
# ✅  Single statement, no locks, no race window
rows_updated = TicketType
  .where(id: ticket_type_id)
  .where("sold_count + ? <= capacity", quantity)
  .update_all("sold_count = sold_count + #{quantity}")

raise InsufficientInventory if rows_updated == 0
```

This translates to a single SQL statement:
```sql
UPDATE ticket_types
SET    sold_count = sold_count + 2
WHERE  id = 1
  AND  sold_count + 2 <= capacity
```

PostgreSQL executes this atomically at the row level. Only one concurrent
writer can increment `sold_count` at a time — the other gets `rows_updated = 0`
and we raise an error. No transactions, no locks, no race window.

**The DB-level CHECK CONSTRAINT** (`sold_count <= capacity`) is a second line
of defence. If there is ever a bug in application code that bypasses the WHERE
guard, the database itself will reject the write with a constraint violation.
This is defence in depth.

#### Trade-offs

| | Atomic UPDATE (our approach) | SELECT FOR UPDATE |
|---|---|---|
| Throughput | High — no lock contention | Low under load |
| Simplicity | Simple single statement | Requires careful lock ordering |
| Race safety | Guaranteed by DB atomicity | Guaranteed, but requires `SERIALIZABLE` or careful `FOR UPDATE` usage |
| Failure mode | Clean error, retry possible | Deadlock risk if multiple rows locked |

**What breaks if you remove the WHERE guard?**
Remove `AND sold_count + ? <= capacity` from the UPDATE and you're back to a
race condition. Two threads that both see `sold_count = 9` will both write
`sold_count = 10` and `sold_count = 11` respectively — the CHECK CONSTRAINT
on the second write will raise a PG exception, so at least you get an error
rather than silent oversell. But the first write goes through, so under very
heavy concurrency you could still oversell once before the constraint fires.

---

### 2. The Price Snapshot Problem

The scenario: a customer is mid-checkout when a promoter bumps the price from
$45 to $99. In a naive implementation the order records the current price at
the time it's written — which may be after the increase.

**Our fix:** `unit_price_cents` is snapshotted from `ticket_types.price_cents`
at the moment the service runs, then written into `order_items`. The
`order_items` table is the immutable record of what was charged.

```ruby
# In PurchaseOrderService#build_line_items:
{
  unit_price_cents: tt.price_cents,   # snapshot taken HERE
  subtotal_cents:   tt.price_cents * qty
}
```

`TicketType.price_cents` can change at any time. `OrderItem.unit_price_cents`
never changes after it's written. This is an intentional denormalisation — the
order is a receipt, not a reference.

**The test that proves it works:**
```ruby
it "charges the price at purchase time, ignoring subsequent promoter changes" do
  original_price = ga_ticket.price_cents
  post_order(...)                             # purchase at $45
  ga_ticket.update!(price_cents: 9999)        # promoter raises to $99.99
  get "/api/v1/orders/#{order_id}"
  expect(item["unit_price_cents"]).to eq(original_price)  # still $45
end
```

---

### 3. Data Model Decisions

**Money is stored in cents (integers), never floats.**
`price_cents: 4500` represents $45.00. Float arithmetic on money produces
rounding errors (e.g., `0.1 + 0.2 = 0.30000000000000004`). Integer cents
are exact. Human-readable prices are formatted only at the API output layer.

**`sold_count` as a counter column, not a subquery.**
`available_count = capacity - sold_count` rather than
`capacity - COUNT(order_items)`. This makes inventory checks a simple integer
comparison on an indexed column rather than a JOIN + aggregate. It's also what
the atomic UPDATE targets directly. The trade-off is that `sold_count` must
be kept in sync — we do this only in `PurchaseOrderService` and `TicketType.reserve!`,
never via ad-hoc updates.

**`order_items.unit_price_cents` is a snapshot, not a foreign-key reference.**
See price snapshot section above. The order is a receipt.

**Monetary CHECK CONSTRAINTs at the DB layer:**
- `sold_count >= 0` — can't go negative
- `sold_count <= capacity` — can't exceed capacity (last resort guard)
- `price_cents >= 0` — no negative prices
- `quantity > 0` — no zero-quantity line items

These constraints live in PostgreSQL, not just ActiveRecord. They survive
direct DB writes, Rails console accidents, and future developers who forget the
rules.

---

### 4. Service Object Pattern

All purchase logic lives in `PurchaseOrderService`, not in a controller or
model. This means:
- Controllers stay thin (parse params → call service → render response)
- The service is independently unit-testable without HTTP overhead
- The business logic is one place to read when something goes wrong

The service returns a `Result` struct (`success?`, `order`, `errors`) instead
of raising exceptions for expected failures. Exceptions are only used for
truly exceptional DB-level problems.

---

### 5. What's Left for Later

The PM mentioned these are deferred:
- **Authentication** — currently a soft email guard on order lookup. Swap in
  Devise/JWT when ready.
- **Payments** — `order.status` is `confirmed` immediately. Add a `pending`
  state and a payment webhook to flip to `confirmed`.
- **Event creation UI** — seeded via `db/seeds.rb`. Add admin-facing
  `EventsController#create/update` when needed.
- **Cancellations** — `TicketType.release!` is implemented and tested; just
  needs an endpoint and `order.status = cancelled` logic.
- **Rate limiting** — important before going to production; Rack::Attack is
  a natural fit.

---

## Project Structure

```
app/
  controllers/
    api/v1/
      events_controller.rb          # GET /events, GET /events/:id
      events/
        ticket_types_controller.rb  # GET /events/:id/ticket_types
      orders_controller.rb          # POST /orders, GET /orders/:id
  models/
    event.rb
    ticket_type.rb                  # contains reserve! and release!
    order.rb
    order_item.rb
  serializers/
    blueprints.rb                   # Blueprinter serializers for all models
  services/
    purchase_order_service.rb       # ← the interesting file

db/
  migrate/                          # 4 migrations
  seeds.rb                          # 4 events, varied scenarios

spec/
  models/models_spec.rb             # unit tests for all models + reserve!
  services/purchase_order_service_spec.rb  # service unit tests incl. concurrency
  requests/
    events_spec.rb                  # HTTP integration tests for events
    orders_spec.rb                  # HTTP integration tests + e2e flow
```
