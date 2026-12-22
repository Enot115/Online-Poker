class AddClubControls < ActiveRecord::Migration[8.0]
  def change
    add_column :poker_tables, :turn_seconds, :integer, default: 20, null: false
    add_column :poker_tables, :max_buy_in, :integer
    add_column :poker_tables, :link_version, :integer, default: 0, null: false
    add_column :table_seats, :missed_turns, :integer, default: 0, null: false
    add_column :users, :blocked, :boolean, null: false, default: false
    add_column :users, :club_admin, :boolean, null: false, default: false
    add_index :users, :club_admin, unique: true, where: "club_admin = TRUE"
    create_table :admin_events do |t|
      t.integer :actor_id, null: false
      t.string :description, null: false
      t.timestamps
    end
    reversible do |dir|
      dir.up do
        # Grant only once, to an account already present at deployment.
        email = ENV["CLUB_OWNER_EMAIL"].to_s.strip.downcase
        if email.present?
          owner = connection.select_value("SELECT id FROM users WHERE email = #{connection.quote(email)}")
          connection.execute("UPDATE users SET club_admin = TRUE WHERE id = #{Integer(owner)}") if owner
          say(owner ? "Club owner assigned" : "No existing club owner matched")
        end
      end
    end
  end
end
