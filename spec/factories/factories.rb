FactoryBot.define do
  factory :customer do
    sequence(:name) { |n| "Moon Cheese Wholesale #{n}" }
    home_system { "Vega" }
    contact_name { "Pat Nebula" }
    contact_email { "pat@moon-cheese.example" }
    payment_terms_days { 30 }
  end

  factory :pilot do
    sequence(:name) { |n| "Pilot #{n}" }
    sequence(:ship_name) { |n| "Ship #{n}" }
  end

  factory :destination do
    sequence(:name) { |n| "System #{n}" }
    region { "Outer Rim" }
    map_x { 100 }
    map_y { 100 }
  end

  factory :auto_review do
    job factory: %i[job delivered]
    due_at { Time.current }
  end

  factory :tariff do
    destination
    rate { 5 }
    starts_on { Date.current }
  end

  factory :job do
    customer
    pilot
    # Starts at 200 to stay clear of the low numbers that tests choose themselves.
    sequence(:reference, 200) { |n| "LF-#{n}" }
    origin { "Vega" }
    destination { "Sirius B" }
    cargo { "Moon cheese" }
    mass_tonnes { 10 }
    quoted_price { 1_000 }
    promised_at { 3.days.from_now }

    trait :in_transit do
      status { :in_transit }
      picked_up_at { 1.day.ago }
    end

    trait :delivered do
      status { :delivered }
      picked_up_at { 5.days.ago }
      delivered_at { 2.days.ago }
      promised_at { 1.day.ago }
    end
  end

  factory :booking do
    customer
    pilot
    cargo { "Socks" }
    mass_tonnes { 40 }
    origin { "Vega" }
    destination { "Sirius B" }
    promised_at { 5.days.from_now.change(sec: 0) }
    quoted_price { 1_500 }
  end

  factory :job_event do
    job
    kind { :arrived }
    description { "Arrived" }
    occurred_at { 1.day.ago }
  end

  factory :note do
    job
    source { :pilot }
    author_name { "Pilot 1" }
    body { "Smooth run." }
  end

  factory :job_charge do
    job
    charge_type { :bribe }
    description { "Harbor master" }
    amount { 200 }
  end

  factory :invoice do
    job factory: %i[job delivered]
    sequence(:number, 200) { |n| "INV-#{n}" }
    issued_on { Date.current }
    due_on { 30.days.from_now.to_date }
  end

  factory :invoice_line do
    invoice
    charge_type { :freight }
    description { "Freight" }
    amount { 1_000 }
  end

  factory :payment_reminder do
    invoice
    stage { :first }
    subject { "Past due" }
    body { "Please pay." }
    amount { 0 }
    prepared_on { Date.current }
  end

  factory :issue do
    job
    kind { :late_job }
    evidence { "Promised for 1 Dec 2026, still in transit." }
    arose_at { 1.day.ago }
  end

  factory :review do
    job
    model { "claude-opus-5-5" }
  end

  factory :score_run do
    model { "claude-opus-5-5" }
    prompt_version { "abcd1234" }
    instructions { "Find unbilled charges." }
    planned_count { 1 }
  end

  factory :job_label do
    job
    model { "claude-haiku-5-5" }
    prompt_version { Labelling::Prompt.version }
    notes_digest { JobLabel.digest(job) }
    events { [] }
    response { {} }
    input_tokens { 1_000 }
    output_tokens { 100 }
    cost_usd { 0.0002 }
  end

  factory :label_run do
    model { "claude-haiku-5-5" }
    planned_count { 3 }
  end

  factory :label_score_run do
    model { "claude-haiku-5-5" }
    prompt_version { "abcd1234" }
    instructions { "Label the notes." }
    planned_count { 1 }
  end
end
