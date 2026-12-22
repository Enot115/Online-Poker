class PokerHand < ApplicationRecord
  class HandInProgressError < StandardError; end
  belongs_to :poker_table
  scope :active, -> { where(finished_at: nil) }

  INTERMISSION = 5.seconds
  def turn_limit
    state.fetch("turn_seconds", 20).seconds
  end

  # A departure can modify the hand without changing whose turn it is.
  before_save do
    if finished_at?
      state.delete("turn_deadline")
    elsif state["current_player_id"]
      previous = state_in_database || {}
      if previous.values_at("street", "current_player_id") != state.values_at("street", "current_player_id")
        state["turn_deadline"] = turn_limit.from_now.to_f
      else
        state["turn_deadline"] ||= (updated_at || Time.current).since(turn_limit).to_f
      end
    end
  end

  after_commit on: [:create, :update] do
    if !finished_at? && state["turn_deadline"]
      TurnTimeoutJob.set(wait_until: Time.at(state["turn_deadline"])).perform_later(id)
    end
  end

  def turn_deadline
    state["turn_deadline"] || (updated_at + turn_limit).to_f
  end

  def turn_expired?
    !finished_at? && state["current_player_id"].present? && Time.current.to_f >= turn_deadline
  end

  def expire_turn!
    poker_table.with_lock do
      lock!
      apply_timeout! if turn_expired?
    end
  end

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
      seats = table.table_seats.active.where(missed_turns: ...TableSeat::AFK_LIMIT).includes(:user).order(:created_at, :id).to_a
      return unless seats.count { |seat| seat.stack.positive? } >= 2
      previous_state = table.poker_hands.order(id: :desc).first&.state
      state = TexasHoldem.new(table:, seats:, previous_state:).start
      state["turn_seconds"] = table.turn_seconds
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
      # Commit the automatic move instead of accepting a late bet.
      next apply_timeout! if turn_expired?
      result = TexasHoldem.new(table: poker_table, seats: []).act(state:, user_id: user.id, action:, raise_to:)
      store_result!(result, move: action)
      poker_table.record!(action.to_s, result["action_text"] || result["last_action"])
    end
    state
  end

  def store_result!(result, move: nil, timeout: false)
    # A browser can receive several moves in one update. Keep only public
    # action data, keyed by seat and sequence, never by display name.
    if move
      actor = result["players"].find { |p| p["user_id"] == state["current_player_id"] }
      seat = TableSeat.lock.find(actor["seat_id"])
      missed = timeout ? seat.missed_turns + 1 : 0
      seat.update!(missed_turns: missed) unless missed == seat.missed_turns
      poker_table.record!("away", "#{actor['name']} · AFK со следующей раздачи") if missed == TableSeat::AFK_LIMIT
      result["move_number"] = state.fetch("move_number", 0) + 1
      label = actor["all_in"] ? "all_in" : move.to_s
      result["moves"] = (state.fetch("moves", []) + [[result["move_number"], actor["seat_id"], label]]).last(12)
    end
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

  private

  def apply_timeout!
    player = state.fetch("players").find { |p| p["user_id"] == state["current_player_id"] }
    action = player.fetch("street_bet") < state.fetch("current_bet") ? "fold" : "check"
    result = TexasHoldem.new(table: poker_table, seats: []).act(state:, user_id: player["user_id"], action:)
    message = "Время вышло · #{result.fetch('action_text')}"
    result["last_action"] = message unless result["finished"]
    store_result!(result, move: action, timeout: true)
    poker_table.record!(action, message)
  end
end
