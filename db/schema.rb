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

ActiveRecord::Schema[8.0].define(version: 2026_12_22_030000) do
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
    t.index ["active_on", "hour", "tier"], unique: true
    t.check_constraint "hour IS NULL OR (hour >= 0 AND hour < 24)", name: "daily_challenges_hour_valid"
    t.check_constraint "reward_chips > 0", name: "daily_challenges_reward_positive"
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
    t.index ["owner_id"]
    t.string "name", null: false
    t.integer "small_blind", null: false
    t.integer "big_blind", null: false
    t.integer "buy_in", null: false
    t.integer "max_players", default: 6, null: false
    t.boolean "active", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.check_constraint "big_blind >= small_blind", name: "poker_tables_blinds_valid"
    t.check_constraint "buy_in >= big_blind", name: "poker_tables_buy_in_valid"
    t.check_constraint "max_players > 0", name: "poker_tables_capacity_positive"
    t.check_constraint "small_blind > 0", name: "poker_tables_small_blind_positive"
  end

  create_table "table_seats", force: :cascade do |t|
    t.integer "poker_table_id", null: false
    t.integer "user_id", null: false
    t.integer "stack", null: false
    t.integer "pending_rebuy", default: 0, null: false
    t.integer "rebuy_version", default: 0, null: false
    t.check_constraint "pending_rebuy >= 0 AND (left_at IS NULL OR pending_rebuy = 0)", name: "valid_pending_rebuy"
    t.datetime "left_at"
    t.datetime "seen_at", null: false, default: -> { "CURRENT_TIMESTAMP" }
    t.index ["user_id"], unique: true, where: "left_at IS NULL", name: "one_active_seat_per_user"
    t.index ["seen_at"], where: "left_at IS NULL", name: "active_seat_expiry"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["poker_table_id", "user_id"], name: "index_active_table_seats_on_table_and_user", unique: true, where: "left_at IS NULL"
    t.index ["poker_table_id"], name: "index_table_seats_on_poker_table_id"
    t.index ["user_id"], name: "index_table_seats_on_user_id"
    t.check_constraint "stack >= 0", name: "table_seats_stack_nonnegative"
  end

  create_table "users", force: :cascade do |t|
    t.string "name", limit: 60, null: false
    t.string "email", null: false
    t.string "password_digest", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "chip_balance", default: 0, null: false
    t.index "LOWER(email)", name: "index_users_on_LOWER_email", unique: true
    t.check_constraint "chip_balance >= 0", name: "users_chip_balance_nonnegative"
  end

  add_foreign_key "poker_tables", "users", column: "owner_id"
  create_table :friendships do |t|
      t.references :sender, null: false, foreign_key: { to_table: :users }
      t.references :recipient, null: false, foreign_key: { to_table: :users }
      t.boolean :accepted, null: false, default: false
      t.string :pair, null: false, index: { unique: true }
      t.timestamps
    end
  create_table :table_invites do |t|
      t.references :poker_table, null: false, foreign_key: true
      t.references :user, null: false, foreign_key: true
      t.index [:user_id, :poker_table_id], unique: true
      t.timestamps
    end
  create_table :table_events do |t|
      t.references :poker_table, null: false, foreign_key: true
      t.string :kind, null: false
      t.text :body, null: false
      t.timestamps
    end
  add_foreign_key "challenge_completions", "daily_challenges"
  add_foreign_key "challenge_completions", "users"
  add_foreign_key "poker_hands", "poker_tables"
  add_foreign_key "table_seats", "poker_tables"
  add_foreign_key "table_seats", "users"
end
