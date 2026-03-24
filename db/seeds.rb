# db/seeds.rb
# ============================================================
# Seeds a realistic set of events and ticket types so you can
# immediately exercise the purchasing flow after `rails db:setup`.
# ============================================================

puts "Clearing existing data..."
OrderItem.delete_all
Order.delete_all
TicketType.delete_all
Event.delete_all

puts "Seeding events..."

# ---------------------------------------------------------------
# 1. Upcoming Concert — mix of ticket tiers, low GA stock
#    (good for testing sold-out / concurrency scenarios)
# ---------------------------------------------------------------
concert = Event.create!(
  name:        "The Midnight — Neon Horizons Tour",
  description: "Synth-pop icons The Midnight bring their Neon Horizons world tour to the Fillmore. " \
               "Expect euphoric 80s-soaked anthems and a stunning light show.",
  venue:       "The Fillmore",
  location:    "San Francisco, CA",
  starts_at:   30.days.from_now.change(hour: 20, min: 0),
  ends_at:     30.days.from_now.change(hour: 23, min: 30),
  status:      "published"
)

TicketType.create!([
  {
    event:       concert,
    name:        "General Admission",
    description: "Standing floor access. Doors open 1 hour before showtime.",
    price_cents: 4500,   # $45.00
    capacity:    5,      # intentionally low — good for concurrency testing
    sold_count:  0,
    active:      true
  },
  {
    event:       concert,
    name:        "VIP",
    description: "Reserved seated section, early entry, and a complimentary drink.",
    price_cents: 12000,  # $120.00
    capacity:    50,
    sold_count:  0,
    active:      true
  },
  {
    event:       concert,
    name:        "Backstage Pass",
    description: "All VIP perks plus meet & greet with the band after the show.",
    price_cents: 35000,  # $350.00
    capacity:    10,
    sold_count:  0,
    active:      true
  }
])

# ---------------------------------------------------------------
# 2. Tech Conference — multi-day, free & paid tiers
# ---------------------------------------------------------------
conf = Event.create!(
  name:        "RubyConf Local 2026",
  description: "A two-day single-track Ruby conference for developers of all skill levels. " \
               "Talks, workshops, and hallway track.",
  venue:       "Moscone Center West",
  location:    "San Francisco, CA",
  starts_at:   60.days.from_now.change(hour: 9, min: 0),
  ends_at:     62.days.from_now.change(hour: 18, min: 0),
  status:      "published"
)

TicketType.create!([
  {
    event:       conf,
    name:        "Community (Free)",
    description: "Complimentary ticket for students and open-source contributors.",
    price_cents: 0,
    capacity:    30,
    sold_count:  0,
    active:      true
  },
  {
    event:       conf,
    name:        "Standard",
    description: "Full 2-day conference pass.",
    price_cents: 29900,  # $299
    capacity:    200,
    sold_count:  42,
    active:      true
  },
  {
    event:       conf,
    name:        "Workshop Add-on",
    description: "Half-day deep-dive workshop on Thursday afternoon (add to any ticket).",
    price_cents: 9900,   # $99
    capacity:    40,
    sold_count:  0,
    sale_starts_at: 10.days.from_now,
    active:      true
  }
])

# ---------------------------------------------------------------
# 3. Food Festival — mostly sold out, one tier remaining
#    (good for testing insufficient inventory errors)
# ---------------------------------------------------------------
festival = Event.create!(
  name:        "Outer Sunset Food Festival",
  description: "50+ vendors, live music, craft beer garden, and cooking demos " \
               "right on the Great Highway.",
  venue:       "Great Highway Park",
  location:    "San Francisco, CA",
  starts_at:   14.days.from_now.change(hour: 11, min: 0),
  ends_at:     14.days.from_now.change(hour: 21, min: 0),
  status:      "published"
)

TicketType.create!([
  {
    event:       festival,
    name:        "General Admission",
    description: "Full-day wristband. Under 12 free with a paying adult.",
    price_cents: 2500,   # $25
    capacity:    500,
    sold_count:  499,    # Only 1 left — great for concurrency tests!
    active:      true
  },
  {
    event:       festival,
    name:        "VIP Lounge",
    description: "Shaded lounge seating, dedicated bar, priority entry.",
    price_cents: 7500,   # $75
    capacity:    50,
    sold_count:  50,     # Fully sold out
    active:      true
  }
])

# ---------------------------------------------------------------
# 4. Draft event — should NOT appear in the public listing
# ---------------------------------------------------------------
Event.create!(
  name:      "Unannounced Mystery Event",
  venue:     "TBD",
  location:  "San Francisco, CA",
  starts_at: 90.days.from_now,
  ends_at:   90.days.from_now + 3.hours,
  status:    "draft"
)

# ---------------------------------------------------------------
# 5. A sample confirmed order (for testing GET /orders/:id)
# ---------------------------------------------------------------
puts "Seeding sample order..."

concert_ga = concert.ticket_types.find_by(name: "General Admission")
concert_vip = concert.ticket_types.find_by(name: "VIP")

sample_order = Order.create!(
  customer_email: "demo@example.com",
  customer_name:  "Demo User",
  status:         "confirmed",
  total_cents:    concert_ga.price_cents * 2 + concert_vip.price_cents
)

OrderItem.create!(
  order:           sample_order,
  ticket_type:     concert_ga,
  quantity:        2,
  unit_price_cents: concert_ga.price_cents,
  subtotal_cents:  concert_ga.price_cents * 2
)
OrderItem.create!(
  order:           sample_order,
  ticket_type:     concert_vip,
  quantity:        1,
  unit_price_cents: concert_vip.price_cents,
  subtotal_cents:  concert_vip.price_cents
)
# Keep sold_count in sync for the sample order
concert_ga.update!(sold_count: concert_ga.sold_count + 2)
concert_vip.update!(sold_count: concert_vip.sold_count + 1)

puts ""
puts "✅  Seed complete!"
puts ""
puts "Events created:"
Event.order(:starts_at).each do |e|
  puts "  [#{e.status.upcase}] #{e.name} — #{e.starts_at.strftime('%b %-d, %Y')}"
  e.ticket_types.each do |tt|
    puts "         #{tt.name}: #{tt.available_count}/#{tt.capacity} available @ $#{'%.2f' % (tt.price_cents/100.0)}"
  end
end
puts ""
puts "Sample order confirmation: #{sample_order.confirmation_number}"
puts "  GET /api/v1/orders/#{sample_order.confirmation_number}?email=demo@example.com"
puts ""
