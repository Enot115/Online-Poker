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

ActiveRecord::Schema[8.0].define(version: 2026_12_22_050000) do
  create_table "admin_events", force: :cascade do |t|
    t.integer "actor_id", null: false
    t.string "description", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
  end

  create_table "challenge_completions", force: :cascade do |t|
    t.integer "daily_challenge_id", null: false
    t.integer "user_id", null: false
    t.integer "reward_chips", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["daily_challenge_id", "user_id"], name: "index_challenge_completions_on_daily_challenge_id_and_user_id", unique: true
    t.index ["daily_challenge_id"], name: "index_challenge_completions_on_daily_challenge_id"
    t.index ["user_id"], name: "index_challenge_completions_on_user_id"
    t.check_constraint "reward_chips > 0", name: "challenge_completions_reward_positive"
  end

  create_table "club_settings", force: :cascade do |t|
    t.string "support_url", limit: 1024
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
  end

  create_table "cosmetic_purchases", force: :cascade do |t|
    t.integer "user_id", null: false
    t.string "sku", null: false
    t.integer "price", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id", "sku"], name: "index_cosmetic_purchases_on_user_id_and_sku", unique: true
    t.index ["user_id"], name: "index_cosmetic_purchases_on_user_id"
  end

  create_table "daily_challenges", force: :cascade do |t|
    t.string "title", null: false
    t.text "prompt", null: false
    t.string "answer", null: false
    t.integer "reward_chips", null: false
    t.date "active_on", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "hour"
    t.integer "tier", default: 0, null: false
    t.index ["active_on", "hour", "tier"], name: "index_daily_challenges_on_active_on_and_hour_and_tier", unique: true
    t.check_constraint "hour IS NULL OR (hour >= 0 AND hour < 24)", name: "daily_challenges_hour_valid"
    t.check_constraint "reward_chips > 0", name: "daily_challenges_reward_positive"
  end

  create_table "friendships", force: :cascade do |t|
    t.integer "sender_id", null: false
    t.integer "recipient_id", null: false
    t.boolean "accepted", default: false, null: false
    t.string "pair", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["pair"], name: "index_friendships_on_pair", unique: true
    t.index ["recipient_id"], name: "index_friendships_on_recipient_id"
    t.index ["sender_id"], name: "index_friendships_on_sender_id"
  end

  create_table "poker_hands", force: :cascade do |t|
    t.integer "poker_table_id", null: false
    t.json "state", default: {}, null: false
    t.datetime "finished_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["poker_table_id"], name: "index_active_poker_hand_per_table", unique: true, where: "finished_at IS NULL"
    t.index ["poker_table_id"], name: "index_poker_hands_on_poker_table_id"
  end

  create_table "poker_tables", force: :cascade do |t|
    t.integer "owner_id"
    t.string "name", null: false
    t.integer "small_blind", null: false
    t.integer "big_blind", null: false
    t.integer "buy_in", null: false
    t.integer "max_players", default: 6, null: false
    t.boolean "active", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "turn_seconds", default: 20, null: false
    t.integer "max_buy_in"
    t.integer "link_version", default: 0, null: false
    t.index ["owner_id"], name: "index_poker_tables_on_owner_id"
    t.check_constraint "big_blind >= small_blind", name: "poker_tables_blinds_valid"
    t.check_constraint "buy_in >= big_blind", name: "poker_tables_buy_in_valid"
    t.check_constraint "max_players > 0", name: "poker_tables_capacity_positive"
    t.check_constraint "small_blind > 0", name: "poker_tables_small_blind_positive"
  end

  create_table "table_events", force: :cascade do |t|
    t.integer "poker_table_id", null: false
    t.string "kind", null: false
    t.text "body", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["poker_table_id"], name: "index_table_events_on_poker_table_id"
  end

  create_table "table_invites", force: :cascade do |t|
    t.integer "poker_table_id", null: false
    t.integer "user_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["poker_table_id"], name: "index_table_invites_on_poker_table_id"
    t.index ["user_id", "poker_table_id"], name: "index_table_invites_on_user_id_and_poker_table_id", unique: true
    t.index ["user_id"], name: "index_table_invites_on_user_id"
  end

  create_table "table_seats", force: :cascade do |t|
    t.integer "poker_table_id", null: false
    t.integer "user_id", null: false
    t.integer "stack", null: false
    t.integer "pending_rebuy", default: 0, null: false
    t.integer "rebuy_version", default: 0, null: false
    t.datetime "left_at"
    t.datetime "seen_at", default: -> { "CURRENT_TIMESTAMP" }, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "missed_turns", default: 0, null: false
    t.index ["poker_table_id", "user_id"], name: "index_active_table_seats_on_table_and_user", unique: true, where: "left_at IS NULL"
    t.index ["poker_table_id"], name: "index_table_seats_on_poker_table_id"
    t.index ["seen_at"], name: "active_seat_expiry", where: "left_at IS NULL"
    t.index ["user_id"], name: "index_table_seats_on_user_id"
    t.index ["user_id"], name: "one_active_seat_per_user", unique: true, where: "left_at IS NULL"
    t.check_constraint "pending_rebuy >= 0 AND (left_at IS NULL OR pending_rebuy = 0)", name: "valid_pending_rebuy"
    t.check_constraint "stack >= 0", name: "table_seats_stack_nonnegative"
  end

  create_table "users", force: :cascade do |t|
    t.string "name", limit: 60, null: false
    t.string "email", null: false
    t.string "password_digest", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "chip_balance", default: 0, null: false
    t.boolean "blocked", default: false, null: false
    t.boolean "club_admin", default: false, null: false
    t.string "deck_style", default: "classic", null: false
    t.string "felt_style", default: "emerald", null: false
    t.index "LOWER(email)", name: "index_users_on_LOWER_email", unique: true
    t.index ["club_admin"], name: "index_users_on_club_admin", unique: true, where: "club_admin = TRUE"
    t.check_constraint "chip_balance >= 0", name: "users_chip_balance_nonnegative"
  end

  add_foreign_key "challenge_completions", "daily_challenges"
  add_foreign_key "challenge_completions", "users"
  add_foreign_key "cosmetic_purchases", "users"
  add_foreign_key "friendships", "users", column: "recipient_id"
  add_foreign_key "friendships", "users", column: "sender_id"
  add_foreign_key "poker_hands", "poker_tables"
  add_foreign_key "poker_tables", "users", column: "owner_id"
  add_foreign_key "table_events", "poker_tables"
  add_foreign_key "table_invites", "poker_tables"
  add_foreign_key "table_invites", "users"
  add_foreign_key "table_seats", "poker_tables"
  add_foreign_key "table_seats", "users"
end
