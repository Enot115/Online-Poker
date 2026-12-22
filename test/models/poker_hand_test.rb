require "test_helper"

class PokerHandTest < ActiveSupport::TestCase
  setup do
    @players = 2.times.map do |index|
      user = User.create!(
        name: "Игрок #{index + 1}",
        email: "poker-player-#{index}-#{SecureRandom.hex(3)}@example.com",
        password: "secure-pass-123"
      )
      user.credit_chips!(200)
      user
    end
    @table = PokerTable.create!(name: "Heads-up", small_blind: 10, big_blind: 20, buy_in: 200)
    @players.each { |player| @table.join!(player) }
    @hand = PokerHand.start_for!(@table)
  end

  test "plays all streets and pays the showdown winner" do
    # Guarantee a single winner here. The next test covers a tied board.
    @hand.state["players"].first["hole_cards"] = %w[AC AD]
    @hand.state["players"].last["hole_cards"] = %w[KC KD]
    @hand.state["deck"] = %w[6S AS AH 5D 7D 8H 2C 3C]
    @hand.save!
    20.times do
      state = @hand.reload.state
      break if state["finished"]

      player = state.fetch("players").find { |entry| entry["user_id"] == state["current_player_id"] }
      action = state["current_bet"] > player["street_bet"] ? "call" : "check"
      @hand.act!(user: User.find(player["user_id"]), action:)
    end

    state = @hand.reload.state
    assert state["finished"]
    assert_equal 5, state["board"].size
    assert_equal 0, state["pot"]
    assert_equal [@players.first.id], state["winner_ids"]
    assert_equal 40, state["players"].first["payout"]
    assert_equal 400, @table.table_seats.sum(:stack)
    assert_equal @table.buy_in + @table.big_blind,
      @table.table_seats.find_by!(user_id: state["winner_ids"].first).stack
    assert_not_nil @hand.reload.finished_at
  end

  test "a shared board pays both players and exposes only public move data" do
    @hand.state["players"].first["hole_cards"] = %w[2C 3D]
    @hand.state["players"].last["hole_cards"] = %w[4C 5D]
    @hand.state["deck"] = %w[6D AS KS QS 7D JS 8D TS]
    @hand.save!
    @hand.act!(user: @players.first, action: "all_in")
    @hand.act!(user: @players.last, action: "call")
    state = @hand.reload.state
    assert_equal [200, 200], state["players"].map { |p| p["payout"] }
    assert_equal [200, 200], @table.table_seats.order(:id).pluck(:stack)
    assert_equal [[1, state["players"].first["seat_id"], "all_in"],
                  [2, state["players"].last["seat_id"], "all_in"]], state["moves"]
  end

  test "fold ends the hand and awards the pot to the remaining player" do
    state = @hand.state
    current_player_id = state.fetch("current_player_id")
    winner = @players.find { |player| player.id != current_player_id }

    @hand.act!(user: User.find(current_player_id), action: "fold")

    assert @hand.reload.state["finished"]
    assert_equal [winner.id], @hand.state["winner_ids"]
    assert_not @hand.state["showdown"]
    assert_equal @table.buy_in + @table.small_blind,
      @table.table_seats.find_by!(user: winner).stack
  end

  test "rejects an action from a player who is not up" do
    current_player_id = @hand.state.fetch("current_player_id")
    other_player = @players.find { |player| player.id != current_player_id }
    original_state = @hand.state

    assert_raises(TexasHoldem::InvalidAction) do
      @hand.act!(user: other_player, action: "check")
    end

    assert_equal original_state, @hand.reload.state
  end

  test "raise updates the amount to call and enforces the minimum" do
    current_player_id = @hand.state.fetch("current_player_id")
    current_player = @players.find { |player| player.id == current_player_id }
    original_state = @hand.state

    assert_raises(TexasHoldem::InvalidAction) do
      @hand.act!(user: current_player, action: "raise", raise_to: 30)
    end
    assert_equal original_state, @hand.reload.state

    @hand.act!(user: current_player, action: "raise", raise_to: 40)

    state = @hand.reload.state
    assert_equal 40, state["current_bet"]
    assert_equal @players.last.id, state["current_player_id"]
    assert_equal 60, state["pot"]
  end

  test "late bet folds once when chips are owed" do
    travel 19.seconds do
      TurnTimeoutJob.perform_now(@hand.id)
      assert_nil @hand.reload.finished_at
    end
    travel 21.seconds do
      @hand.act!(user: @players.first, action: "all_in")
      TurnTimeoutJob.perform_now(@hand.id)
      assert_equal [@players.last.id], @hand.reload.state["winner_ids"]
      assert_equal 1, @table.table_events.where(kind: "fold").count
      assert_equal [190, 210], @table.table_seats.order(:id).pluck(:stack)
    end
  end

  test "free move checks and the same player gets a fresh deadline on the flop" do
    @hand.act!(user: @players.first, action: "call")
    travel 21.seconds do
      2.times { TurnTimeoutJob.perform_now(@hand.id) }
      assert_equal "flop", @hand.reload.state["street"]
      assert_equal @players.last.id, @hand.state["current_player_id"]
      assert_in_delta 20, @hand.turn_deadline - Time.current.to_f, 0.01
      assert_equal 1, @table.table_events.where(kind: "check").count
    end
  end
end
