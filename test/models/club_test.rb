require "test_helper"

class ClubTest < ActiveSupport::TestCase
  setup do
    @a, @b, @c = %w[one two three].map do |n|
      User.create!(name: n, email: "#{n}@example.org", password: "example-123", chip_balance: 500)
    end
    @room = PokerTable.create!(name: "Friends", owner: @a, small_blind: 5, big_blind: 10, max_players: 3, buy_in: 100)
  end

  test "only owner and invitees see a private table" do
    TableInvite.create!(user: @b, poker_table: @room)
    assert PokerTable.visible_to(@b).exists?(@room.id)
    assert_not PokerTable.visible_to(@c).exists?(@room.id)
    assert_not PokerTable.visible_to(nil).exists?(@room.id)
  end

  test "three independent rewards per hour" do
    tasks = DailyChallenge.tasks
    assert_equal [250, 500, 1000], tasks.map(&:reward_chips)
    tasks.each do |task|
      assert task.solve!(user: @a, answer: task.answer)
      assert_not task.solve!(user: @a, answer: task.answer)
    end
    assert_equal 2250, @a.reload.chip_balance
  end

  test "a short all-in and a departure conserve chips" do
    seat = @room.join!(@a)
    @room.join!(@b)
    seat.update!(stack: 16)
    hand = @room.start_hand_if_ready!
    hand.act!(user: @a, action: "all_in")
    hand.store_result!(TexasHoldem.new(table: @room, seats: []).depart(hand.state, seat.id))
    seat.reload.cash_out!
    hand.act!(user: @b, action: "call")
    assert hand.reload.finished_at
    assert_equal 916, @room.table_seats.sum(:stack) + @a.reload.chip_balance + @b.reload.chip_balance
  end

  test "visible combination handles low ace and royal flush" do
    assert_equal 4, HandLabel.index(%w[AS 2H 3S 4D 5C])
    assert_equal 9, HandLabel.index(%w[AS KS QS JS TS 6H 5D])
  end
end
