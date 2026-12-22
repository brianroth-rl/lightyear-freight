# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[7.1].define(version: 2026_12_22_000015) do
  create_table "accounts", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.string "name", null: false
    t.string "home_system", null: false
    t.string "contact_name", null: false
    t.string "contact_email", null: false
    t.integer "payment_terms_days", default: 30, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "industry"
    t.text "about"
    t.string "contact_role"
    t.string "phone"
    t.string "address"
    t.integer "employees"
    t.date "account_since"
    t.string "logo_url", limit: 500
    t.string "wiki_url"
    t.index ["name"], name: "index_accounts_on_name", unique: true
  end

  create_table "auto_review_settings", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.boolean "enabled", default: false, null: false
    t.decimal "daily_limit_usd", precision: 6, scale: 2, default: "0.25", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
  end

  create_table "auto_reviews", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.bigint "review_id"
    t.integer "status", default: 0, null: false
    t.datetime "due_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["job_id"], name: "index_auto_reviews_on_job_id", unique: true
    t.index ["review_id"], name: "index_auto_reviews_on_review_id"
  end

  create_table "booking_messages", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.bigint "booking_id", null: false
    t.integer "role", null: false
    t.text "typed"
    t.json "content", null: false
    t.boolean "usable", default: true, null: false
    t.integer "input_tokens"
    t.integer "cache_write_tokens"
    t.integer "cache_read_tokens"
    t.integer "output_tokens"
    t.decimal "cost_usd", precision: 10, scale: 6
    t.integer "duration_ms"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["booking_id"], name: "index_booking_messages_on_booking_id"
  end

  create_table "booking_score_runs", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.string "model", null: false
    t.string "prompt_version", null: false
    t.text "instructions", null: false
    t.integer "planned_count", null: false
    t.json "results", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
  end

  create_table "bookings", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.integer "status", default: 0, null: false
    t.bigint "customer_id"
    t.bigint "pilot_id"
    t.bigint "job_id"
    t.string "cargo"
    t.integer "mass_tonnes"
    t.string "origin"
    t.string "destination"
    t.datetime "promised_at"
    t.integer "quoted_price"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.json "hand_set"
    t.json "chat_setup"
    t.integer "chat_status", default: 0, null: false
    t.integer "chat_run", default: 0, null: false
    t.datetime "chat_active_at"
    t.string "chat_error"
    t.bigint "seller_id"
    t.integer "quantity"
    t.index ["customer_id"], name: "index_bookings_on_customer_id"
    t.index ["job_id"], name: "index_bookings_on_job_id", unique: true
    t.index ["pilot_id"], name: "index_bookings_on_pilot_id"
    t.index ["seller_id"], name: "index_bookings_on_seller_id"
  end

  create_table "destinations", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.string "name", null: false
    t.string "region", null: false
    t.string "terrain"
    t.string "port"
    t.string "known_for"
    t.text "about"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "map_x"
    t.integer "map_y"
    t.string "picture_url", limit: 500
    t.string "scenery_url", limit: 500
    t.string "wiki_url"
    t.string "sector"
    t.string "grid_square"
    t.string "climate"
    t.string "population"
    t.string "natives"
    t.integer "day_hours"
    t.integer "diameter_km"
    t.integer "suns"
    t.integer "moons"
    t.index ["name"], name: "index_destinations_on_name", unique: true
  end

  create_table "invoice_lines", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.bigint "invoice_id", null: false
    t.integer "charge_type", null: false
    t.string "description", null: false
    t.integer "amount", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["invoice_id"], name: "index_invoice_lines_on_invoice_id"
  end

  create_table "invoices", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.string "number", null: false
    t.date "issued_on", null: false
    t.date "due_on", null: false
    t.date "paid_on"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "payment_undone_at"
    t.index ["job_id"], name: "index_invoices_on_job_id", unique: true
    t.index ["number"], name: "index_invoices_on_number", unique: true
  end

  create_table "issues", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.integer "kind", null: false
    t.integer "status", default: 0, null: false
    t.text "evidence", null: false
    t.integer "amount"
    t.string "dismissal_reason"
    t.datetime "arose_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "review_id"
    t.string "charge_type", default: "", null: false
    t.string "calculation"
    t.text "explanation"
    t.index ["job_id", "kind", "charge_type"], name: "index_issues_on_job_id_and_kind_and_charge_type", unique: true
    t.index ["review_id"], name: "index_issues_on_review_id"
    t.index ["status"], name: "index_issues_on_status"
  end

  create_table "items", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "name", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.decimal "unit_weight_kg", precision: 10, scale: 3
    t.index ["account_id", "name"], name: "index_items_on_account_id_and_name", unique: true
  end

  create_table "job_charges", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.integer "charge_type", null: false
    t.string "description", null: false
    t.integer "amount", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["job_id"], name: "index_job_charges_on_job_id"
  end

  create_table "job_events", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.integer "kind", null: false
    t.string "description", null: false
    t.datetime "occurred_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["job_id"], name: "index_job_events_on_job_id"
  end

  create_table "jobs", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.string "reference", null: false
    t.bigint "customer_id", null: false
    t.bigint "pilot_id", null: false
    t.string "origin", null: false
    t.string "destination", null: false
    t.string "cargo", null: false
    t.integer "mass_tonnes", null: false
    t.integer "quoted_price", null: false
    t.integer "status", default: 0, null: false
    t.datetime "promised_at", null: false
    t.datetime "picked_up_at"
    t.datetime "delivered_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.decimal "tariff_rate", precision: 5, scale: 2
    t.integer "tariff_amount"
    t.integer "distance_light_years"
    t.json "route_stops"
    t.integer "travel_hours"
    t.integer "distance_price"
    t.bigint "seller_id"
    t.integer "quantity"
    t.datetime "planned_pickup_at"
    t.datetime "pilot_assigned_at"
    t.integer "docking_fee"
    t.json "transit_fees"
    t.index ["customer_id"], name: "index_jobs_on_customer_id"
    t.index ["destination"], name: "index_jobs_on_destination"
    t.index ["pilot_id"], name: "index_jobs_on_pilot_id"
    t.index ["reference"], name: "index_jobs_on_reference", unique: true
    t.index ["seller_id"], name: "index_jobs_on_seller_id"
    t.index ["status"], name: "index_jobs_on_status"
  end

  create_table "lanes", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.bigint "from_id", null: false
    t.bigint "to_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["from_id", "to_id"], name: "index_lanes_on_from_id_and_to_id", unique: true
    t.index ["to_id"], name: "index_lanes_on_to_id"
  end

  create_table "notes", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.integer "source", null: false
    t.string "author_name", null: false
    t.text "body", null: false
    t.datetime "recorded_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["job_id"], name: "index_notes_on_job_id"
  end

  create_table "payment_reminders", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.bigint "invoice_id", null: false
    t.integer "stage", null: false
    t.integer "status", default: 0, null: false
    t.string "subject", null: false
    t.text "body", null: false
    t.integer "amount", null: false
    t.boolean "edited", default: false, null: false
    t.date "prepared_on", null: false
    t.datetime "decided_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["invoice_id", "stage"], name: "index_payment_reminders_on_invoice_id_and_stage", unique: true
    t.index ["status"], name: "index_payment_reminders_on_status"
  end

  create_table "pilots", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.string "name", null: false
    t.string "ship_name", null: false
    t.integer "status", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "call_sign"
    t.string "species"
    t.string "homeworld"
    t.text "about"
    t.string "licence"
    t.integer "flight_hours"
    t.string "phone"
    t.date "joined_on"
    t.string "picture_url"
    t.string "wiki_url"
    t.index ["name"], name: "index_pilots_on_name", unique: true
  end

  create_table "reviews", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.bigint "job_id", null: false
    t.integer "status", default: 0, null: false
    t.string "model", null: false
    t.string "prompt_version"
    t.json "request"
    t.json "response"
    t.json "findings"
    t.integer "input_tokens"
    t.integer "output_tokens"
    t.decimal "cost_usd", precision: 10, scale: 6
    t.integer "duration_ms"
    t.string "error"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["job_id"], name: "index_reviews_on_job_id"
  end

  create_table "rule_runs", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.integer "opened_count", null: false
    t.integer "resolved_count", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "started_by", default: 0, null: false
  end

  create_table "score_runs", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.string "model", null: false
    t.string "prompt_version", null: false
    t.text "instructions", null: false
    t.integer "planned_count", null: false
    t.json "results", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
  end

  create_table "simulations", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.boolean "enabled", default: false, null: false
    t.datetime "switched_on_at"
    t.datetime "simulated_through"
    t.integer "pickups", default: 0, null: false
    t.integer "deliveries", default: 0, null: false
    t.integer "payments", default: 0, null: false
    t.text "problem"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "new_jobs", default: 0, null: false
  end

  create_table "system_charges", charset: "utf8mb4", collation: "utf8mb4_0900_ai_ci", force: :cascade do |t|
    t.bigint "destination_id", null: false
    t.decimal "amount", precision: 8, scale: 2, null: false
    t.date "starts_on", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "kind", default: 0, null: false
    t.index ["destination_id", "kind", "starts_on"], name: "index_system_charges_on_destination_id_and_kind_and_starts_on", unique: true
  end

  add_foreign_key "auto_reviews", "jobs"
  add_foreign_key "auto_reviews", "reviews"
  add_foreign_key "booking_messages", "bookings"
  add_foreign_key "bookings", "accounts", column: "customer_id"
  add_foreign_key "bookings", "accounts", column: "seller_id"
  add_foreign_key "bookings", "jobs"
  add_foreign_key "bookings", "pilots"
  add_foreign_key "invoice_lines", "invoices"
  add_foreign_key "invoices", "jobs"
  add_foreign_key "issues", "jobs"
  add_foreign_key "issues", "reviews"
  add_foreign_key "items", "accounts"
  add_foreign_key "job_charges", "jobs"
  add_foreign_key "job_events", "jobs"
  add_foreign_key "jobs", "accounts", column: "customer_id"
  add_foreign_key "jobs", "accounts", column: "seller_id"
  add_foreign_key "jobs", "pilots"
  add_foreign_key "lanes", "destinations", column: "from_id"
  add_foreign_key "lanes", "destinations", column: "to_id"
  add_foreign_key "notes", "jobs"
  add_foreign_key "payment_reminders", "invoices"
  add_foreign_key "reviews", "jobs"
  add_foreign_key "system_charges", "destinations"
end
