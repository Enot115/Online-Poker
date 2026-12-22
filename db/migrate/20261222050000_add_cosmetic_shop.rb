class AddCosmeticShop < ActiveRecord::Migration[8.0]
  def change
    add_column :users, :deck_style, :string, default: "classic", null: false
    add_column :users, :felt_style, :string, default: "emerald", null: false
    create_table :cosmetic_purchases do |t|
      t.references :user, null: false, foreign_key: true
      t.string :sku, null: false
      t.integer :price, null: false
      t.timestamps
      t.index [:user_id, :sku], unique: true
    end
    create_table :club_settings do |t|
      t.string :support_url, limit: 1024
      t.timestamps
    end
  end
end
