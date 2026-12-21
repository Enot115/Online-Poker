class AddClubFeatures < ActiveRecord::Migration[8.0]
  def change
    add_column :daily_challenges, :tier, :integer, default: 0, null: false
    remove_index :daily_challenges, column: [:active_on, :hour], unique: true
    add_index :daily_challenges, [:active_on, :hour, :tier], unique: true
    add_reference :poker_tables, :owner, foreign_key: { to_table: :users }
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
  end
end
