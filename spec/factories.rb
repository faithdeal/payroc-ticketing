FactoryBot.define do
  factory :event do
    name        { Faker::Music.band + " Live" }
    description { Faker::Lorem.paragraph }
    venue       { Faker::Company.name + " Arena" }
    location    { "#{Faker::Address.city}, #{Faker::Address.state_abbr}" }
    starts_at   { 30.days.from_now.change(hour: 19) }
    ends_at     { 30.days.from_now.change(hour: 22) }
    status      { "published" }

    trait :draft do
      status { "draft" }
    end

    trait :cancelled do
      status { "cancelled" }
    end

    trait :past do
      starts_at { 7.days.ago.change(hour: 19) }
      ends_at   { 7.days.ago.change(hour: 22) }
    end

    trait :with_ticket_types do
      after(:create) do |event|
        create(:ticket_type, :ga,  event: event)
        create(:ticket_type, :vip, event: event)
      end
    end
  end

  factory :ticket_type do
    association :event

    name        { "General Admission" }
    description { "Standard entry" }
    price_cents { 5000 }  # $50
    capacity    { 100 }
    sold_count  { 0 }
    active      { true }

    trait :ga do
      name        { "General Admission" }
      price_cents { 3500 }
      capacity    { 200 }
    end

    trait :vip do
      name        { "VIP" }
      price_cents { 15000 }
      capacity    { 20 }
    end

    trait :sold_out do
      sold_count { capacity }
    end

    # One ticket remaining — perfect for concurrency tests
    trait :last_ticket do
      capacity   { 10 }
      sold_count { 9 }
    end

    trait :inactive do
      active { false }
    end

    trait :sale_not_started do
      sale_starts_at { 5.days.from_now }
    end

    trait :sale_ended do
      sale_ends_at { 1.day.ago }
    end

    trait :free do
      price_cents { 0 }
      name        { "Free Admission" }
    end
  end

  factory :order do
    customer_email { Faker::Internet.email }
    customer_name  { Faker::Name.name }
    status         { "confirmed" }
    total_cents    { 5000 }
  end

  factory :order_item do
    association :order
    association :ticket_type
    quantity         { 1 }
    unit_price_cents { ticket_type.price_cents }
    subtotal_cents   { quantity * unit_price_cents }
  end
end
