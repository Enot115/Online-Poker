class EnforceSingleSeat < ActiveRecord::Migration[8.0]
  class Seat < ActiveRecord::Base
    self.table_name = "table_seats"
  end
  class Hand < ActiveRecord::Base
    self.table_name = "poker_hands"
  end
  class Account < ActiveRecord::Base
    self.table_name = "users"
  end
  class Event < ActiveRecord::Base
    self.table_name = "table_events"
  end

  def up
    # Keep the repair, stack refunds and unique index in one transaction.
    if connection.adapter_name == "PostgreSQL"
      execute "LOCK TABLE poker_tables, poker_hands, table_seats IN SHARE ROW EXCLUSIVE MODE"
    end
    active = Seat.where(left_at: nil)
    duplicates = active.group(:user_id).having("COUNT(*) > 1").pluck(:user_id)
    active.where(user_id: duplicates).distinct.pluck(:poker_table_id).each do |room|
      seats = active.where(poker_table_id: room).order(:user_id).to_a
      hand = Hand.where(poker_table_id: room, finished_at: nil).sole
      state = hand.state.deep_dup
      players = state.fetch("players").index_by { |p| p.fetch("seat_id") }
      # Only stale, fully duplicated, pre-flop rooms. Never touch another game.
      unless hand.updated_at < 5.minutes.ago && state["street"] == "preflop" &&
          !state["finished"] && seats.all? { |s| duplicates.include?(s.user_id) } &&
          players.keys.sort == seats.map(&:id).sort &&
          players.values.sum { |p| p.fetch("total_bet") } == state.fetch("pot")
        raise "Active hand requires manual reconciliation"
      end
      seats.each do |seat|
        player = players.fetch(seat.id)
        stack, bet = player.values_at("stack", "total_bet")
        refund = stack + bet
        unless player["user_id"] == seat.user_id && !player["folded"] && !player["all_in"] &&
            stack >= 0 && bet >= 0 && [stack, refund].include?(seat.stack)
          raise "Seat changed during repair"
        end
        Account.lock.find(seat.user_id).increment!(:chip_balance, refund)
        seat.update!(stack: 0, left_at: Time.current)
        player.merge!("refunded" => refund, "stack" => 0, "departed" => true)
      end
      message = "Зависшая раздача отменена. Стеки и ставки возвращены игрокам."
      state.merge!("cancelled" => true, "finished" => true, "pot" => 0, "current_player_id" => nil,
        "pending_player_ids" => [], "winner_ids" => [], "winner_hands" => [], "last_action" => message)
      hand.update!(state: state, finished_at: Time.current)
      Event.create!(poker_table_id: room, kind: "leave", body: message)
    end
    add_column :table_seats, :seen_at, :datetime, default: -> { "CURRENT_TIMESTAMP" }, null: false
    add_index :table_seats, :user_id, unique: true, where: "left_at IS NULL", name: "one_active_seat_per_user"
    add_index :table_seats, :seen_at, where: "left_at IS NULL", name: "active_seat_expiry"
  end

  def down
    remove_index :table_seats, name: "one_active_seat_per_user"
    remove_index :table_seats, name: "active_seat_expiry"
    remove_column :table_seats, :seen_at
  end
end
