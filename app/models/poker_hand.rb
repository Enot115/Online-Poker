class PokerHand < ApplicationRecord
  class HandInProgressError < StandardError; end
  belongs_to :poker_table
  scope :active, -> { where(finished_at: nil) }

  INTERMISSION = 5.seconds

  def self.start_next!(table, previous_id:, user:, seat_id:)
    table.with_lock do
      latest = table.poker_hands.order(id: :desc).first
      next unless latest&.finished_at && latest.id.to_s == previous_id.to_s
      next if latest.finished_at + INTERMISSION > Time.current
      next unless table.active? && table.table_seats.active.exists?(id: seat_id, user_id: user.id)
      start_for!(table)
    end
  end

  def self.start_for!(table)
    table.with_lock do
      active_hand = table.poker_hands.active.first
      return active_hand if active_hand
      seats = table.table_seats.active.includes(:user).order(:created_at, :id).to_a
      return unless seats.count { |seat| seat.stack.positive? } >= 2
      previous_state = table.poker_hands.order(id: :desc).first&.state
      state = TexasHoldem.new(table:, seats:, previous_state:).start
      hand = create!(poker_table: table, state:, finished_at: (Time.current if state["finished"]))
      hand.settle_seats!
      table.record!("deal", state["action_text"] || state["last_action"])
      hand
    end
  end

  def act!(user:, action:, raise_to: nil, revision: nil)
    poker_table.with_lock do
      lock!
      raise HandInProgressError if finished_at? || (revision && revision != updated_at.iso8601(6))
      result = TexasHoldem.new(table: poker_table, seats: []).act(state:, user_id: user.id, action:, raise_to:)
      store_result!(result)
      poker_table.record!(action.to_s, result["action_text"] || result["last_action"])
    end
    state
  end

  def store_result!(result)
    update!(state: result, finished_at: (Time.current if result["finished"]))
    settle_seats!
    if result["finished"]
      poker_table.record!("win", "Победа · " + result["winner_hands"].map { |w| w["name"] }.join(", "))
    end
  end

  def settle_seats!
    state["players"].each do |p|
      seat = TableSeat.lock.find(p.fetch("seat_id"))
      if seat.left_at?
        # A player who left after committing their last chips can still win.
        seat.user.credit_chips!(p["stack"]) if finished_at? && p["all_in"] && p["stack"].positive?
      else
        # A rebuy is outside the current pot and cannot change an all-in.
        if finished_at?
          seat.update!(stack: p.fetch("stack") + seat.pending_rebuy, pending_rebuy: 0)
        else
          seat.update!(stack: p.fetch("stack"))
        end
      end
    end
  end
end
