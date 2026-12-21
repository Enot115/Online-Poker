require "test_helper"

class RebuyTest < ActiveSupport::TestCase
  setup do
    @a, @b, @c = %w[ra rb rc].map do |n|
      User.create!(name: n, email: "#{n}@example.com", password: "example-123", chip_balance: 1000)
    end
    @table = PokerTable.create!(name: "Rebuy", buy_in: 200, small_blind: 5, big_blind: 10, max_players: 3)
    @seat = @table.join!(@a)
  end

  test "the timer cannot start early or deal twice" do
    @table.join!(@b)
    prior = @table.start_hand_if_ready!
    prior.act!(user: @a, action: "fold")
    request = -> { PokerHand.start_next!(@table, previous_id: prior.id, user: @a, seat_id: @seat.id) }
    assert_nil request.call
    travel 6.seconds do
      assert_difference("PokerHand.count", 1) { 2.times { request.call } }
      assert_equal 1, @table.poker_hands.active.count
    end
  end

  test "transfer once, reject duplicate, return full stack" do
    assert_equal :applied, @seat.rebuy!(125, version: "0")
    assert_raises(TableSeat::RebuyError) { @seat.rebuy!(125, version: "0") }
    assert_equal 675, @a.reload.chip_balance
    assert_equal 325, @seat.reload.stack
    assert_equal 325, @table.release_seat!(@seat.id)
    assert_equal 1000, @a.reload.chip_balance
    assert_raises(TableSeat::RebuyError) { @seat.rebuy!(1, version: "1") }
  end

  test "invalid and unfunded amounts do not affect either balance" do
    [0, -1, 0.1].each do |amount|
      assert_raises(TableSeat::RebuyError) { @seat.rebuy!(amount, version: "0") }
    end
    assert_raises(User::InsufficientChipsError) { @seat.rebuy!(801, version: "0") }
    assert_equal 800, @a.reload.chip_balance
    assert_equal 200, @seat.reload.stack
    assert_equal 0, @seat.rebuy_version
  end

  test "queued chips stay out of an all-in until settlement" do
    @table.join!(@b)
    hand = @table.start_hand_if_ready!
    hand.act!(user: @a, action: "all_in")
    snapshot = hand.state.deep_dup
    assert_equal :queued, @seat.rebuy!(100, version: "0")
    assert_equal :queued, @seat.rebuy!(30, version: "1")
    assert_equal snapshot, hand.reload.state
    assert_equal 0, @seat.reload.stack
    hand.act!(user: @b, action: "fold")
    assert_equal 340, @seat.reload.stack
    assert_equal 0, @seat.pending_rebuy
    assert_equal 670, @a.reload.chip_balance
    assert_equal 530, @table.table_seats.sum(:stack)
  end

  test "leaving before settlement refunds the pending transfer" do
    [@b, @c].each { |u| @table.join!(u) }
    hand = @table.start_hand_if_ready!
    assert_equal :queued, @seat.rebuy!(110, version: "0")
    assert_equal 310, @table.release_seat!(@seat.id)
    assert_equal 1000, @a.reload.chip_balance
    assert_equal 0, @seat.reload.pending_rebuy
    assert_nil hand.reload.finished_at
  end
end
