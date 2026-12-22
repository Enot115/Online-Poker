require "test_helper"

class ClubControlsTest < ActionDispatch::IntegrationTest
  setup do
    @owner, @guest = %w[host visitor].map do |name|
      User.create!(name:, email: "#{name}@example.org", password: "example-123", chip_balance: 1000)
    end
    @room = PokerTable.create!(name: "Friends", owner: @owner, small_blind: 5, big_blind: 10,
      max_players: 3, buy_in: 100, max_buy_in: 300, turn_seconds: 15)
    @link = room_link_path(@room, @room.signed_id(purpose: @room.link_purpose, expires_in: 24.hours))
  end

  def login(user)
    post login_path, params: { email: user.email, password: "example-123" }
  end

  test "private invitation survives login and requires explicit acceptance" do
    get @link
    assert_response :success
    login(@guest)
    assert_redirected_to @link
    assert_not PokerTable.visible_to(@guest).exists?(@room.id)
    post @link
    assert_redirected_to table_path(@room)
    follow_redirect!
    assert_select "#share-url", count: 0
    assert_select ".entry-form input[max='300']"
    assert_equal 1000, @guest.reload.chip_balance
    [99,301].each do |bad|
      post join_table_path(@room), params: {amount: bad}
      assert_empty @room.table_seats
    end
    post join_table_path(@room), params: {amount: 220}
    assert_equal 780, @guest.reload.chip_balance
    assert_equal 220, @room.table_seats.sole.stack
  end

  test "links expire and rotating links disables earlier copies" do
    login(@owner)
    get table_path(@room)
    assert_select "#share-url"
    get club_path
    assert_select ".room-rules"
    travel 25.hours do
      get @link
      assert_redirected_to root_path
    end
    post rotate_room_path(@room)
    login(@guest)
    post @link
    assert_redirected_to root_path
    assert_empty TableInvite.where(user: @guest)
  end

  test "only an empty room can change rules" do
    login(@owner)
    settings = {places: 4, blind: 50, turn_seconds: 30, buy_in: 200, max_buy_in: 900}
    post create_room_path, params: settings.merge(name: "New")
    assert_equal 900, PokerTable.find_by!(name: "New").max_buy_in
    patch room_settings_path(@room), params: settings
    assert_equal [4,25,50,30,200,900], @room.reload.values_at(:max_players,:small_blind,:big_blind,:turn_seconds,:buy_in,:max_buy_in)
    @room.join!(@owner)
    patch room_settings_path(@room), params: settings.merge(turn_seconds: 60)
    assert_equal 30, @room.reload.turn_seconds
  end

  test "two consecutive timeouts sit out until the player returns" do
    seat = @room.join!(@owner)
    @room.join!(@guest)
    first = @room.start_hand_if_ready!
    assert_in_delta 15, first.turn_deadline - Time.current.to_f, 1
    travel 16.seconds do
      first.expire_turn!
      assert_equal 1, seat.reload.missed_turns
      next_hand = @room.start_hand_if_ready!
      next_hand.act!(user: @guest, action: "raise", raise_to: 30)
    end
    travel 33.seconds do
      @room.poker_hands.active.sole.expire_turn!
      assert seat.reload.away?
      assert_nil @room.start_hand_if_ready!
      login(@owner)
      get table_path(@room)
      assert_select ".away-note"
      post resume_table_path(@room), params: {seat_id: seat.id}
      assert_not seat.reload.away?
      assert @room.start_hand_if_ready!
    end
  end

  test "only the admin can change a balance, block access or close empty tables" do
    login(@guest)
    get admin_path
    assert_response :forbidden
    post admin_player_path(@owner), params: { operation: "block" }
    assert_response :forbidden
    post admin_table_path(@room), params: { operation: "close" }
    assert_response :forbidden
    @owner.update!(club_admin: true)
    login(@owner)
    get admin_path
    assert_response :success
    post admin_player_path(@guest), params: {operation: "balance", balance: 710, previous: 1000}
    assert_equal 710, @guest.reload.chip_balance
    post admin_player_path(@guest), params: {operation: "balance", balance: 800, previous: 1000}
    assert_equal 710, @guest.reload.chip_balance
    @room.join!(@guest)
    post admin_table_path(@room), params: {operation: "close"}
    assert @room.reload.active?
    post admin_player_path(@guest), params: {operation: "block"}
    assert @guest.reload.blocked?
    assert_equal 710, @guest.chip_balance
    assert_empty @room.table_seats.active
    post admin_table_path(@room), params: {operation: "close"}
    assert_not @room.reload.active?
    assert_equal 3, AdminEvent.count
    login(@guest)
    assert_redirected_to login_path
  end
end
