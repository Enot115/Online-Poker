class AddSeatRebuys < ActiveRecord::Migration[8.0]
  def change
    add_column :table_seats, :pending_rebuy, :integer, null: false, default: 0
    add_column :table_seats, :rebuy_version, :integer, null: false, default: 0
    add_check_constraint :table_seats, "pending_rebuy >= 0 AND (left_at IS NULL OR pending_rebuy = 0)",
      name: "valid_pending_rebuy"
  end
end
