require "test_helper"

class CoreGameplayTest < ActionDispatch::IntegrationTest
  setup do
    @user = User.create!(name: "Игрок", email: "player@example.com", password: "secure-pass-123")
    @challenge = DailyChallenge.tasks(@user).first
  end

  test "each answer pays once and renders a new readable problem immediately" do
    sign_in(@user)
    get earn_chips_path
    assert_select ".equation", count: 3
    assert_select ".equation", /∫₀¹/
    assert_select ".equation", text: /\\/, count: 0
    assert_select "input[name=challenge_id][value='#{@challenge.revision}']"

    params = { answer: " #{@challenge.answer} ", challenge_id: @challenge.revision }
    post solve_daily_challenge_path, params: params
    assert_redirected_to earn_chips_path
    follow_redirect!
    assert_select ".flash-notice", /начислено #{@challenge.reward_chips} фишек/
    assert_select ".balance-large", /#{@challenge.reward_chips}/
    assert_select ".week-days .day-done.day-current", count: 1
    assert_select ".equation", text: @challenge.prompt, count: 0

    post solve_daily_challenge_path, params: params
    follow_redirect!
    assert_select ".flash-alert", /уже сменилась/
    assert_equal @challenge.reward_chips, @user.reload.chip_balance
  end

  test "an incorrect answer does not grant chips" do
    sign_in(@user)

    post solve_daily_challenge_path, params: { answer: (@challenge.answer.to_i + 1).to_s, challenge_id: @challenge.revision }

    assert_redirected_to earn_chips_path
    follow_redirect!
    assert_select ".flash-alert", "Ответ неверный. Попробуйте ещё раз."
    assert_equal 0, @user.reload.chip_balance
  end

  test "a guest must sign in before claiming a reward" do
    post solve_daily_challenge_path, params: { answer: @challenge.answer, challenge_id: @challenge.revision }

    assert_redirected_to login_path
    assert_equal 0, @user.reload.chip_balance
  end

  test "weekly challenge series reflects completed challenge dates" do
    previous_challenge = DailyChallenge.create!(
      title: "Вчерашняя задача",
      prompt: "10 × 10 = ?",
      answer: "100",
      reward_chips: 250,
      active_on: Date.yesterday,
      hour: Time.current.hour
    )
    previous_challenge.challenge_completions.create!(user: @user, reward_chips: 250)
    sign_in(@user)

    get earn_chips_path

    assert_response :success
    assert_select ".week-days > div", count: 7
    assert_select ".week-days > div.day-done", count: 1
    assert_select ".week-days > div.day-current", count: 1
    assert_select ".week-days > div.day-done.day-current", count: 0
  end

  test "third invited player sits mid-hand and gets cards on the next auto deal" do
    owner, friend = %w[host guest].map do |name|
      User.create!(name:, email: "#{name}@example.org", password: "example-123", chip_balance: 200)
    end
    table = PokerTable.create!(name: "Friends", owner:, small_blind: 5, big_blind: 10, max_players: 3, buy_in: 100)
    table.join!(owner)
    TableInvite.create!(user: friend, poker_table: table)
    table.join!(friend)
    hand = table.start_hand_if_ready!
    snapshot = hand.state.deep_dup
    TableInvite.create!(user: @user, poker_table: table)
    @user.credit_chips!(200)
    sign_in(@user)
    get table_path(table)
    assert_select "form[action='#{join_table_path(table)}']"
    post join_table_path(table)
    follow_redirect!
    assert_select ".seat-you .hole-cards", count: 0
    assert_select ".game-actions", count: 0
    assert_equal snapshot, hand.reload.state
    seat = @user.table_seats.active.sole
    assert_equal 100, seat.stack
    assert_equal 100, @user.reload.chip_balance
    hand.act!(user: owner, action: "fold")
    travel 6.seconds do
      post next_hand_path(table), params: { previous_id: hand.id, seat_id: seat.id }
      assert_response :no_content
      assert_equal 3, table.poker_hands.active.sole.state["players"].size
      get table_path(table)
      assert_select ".seat-you .hole-cards .playing-card", count: 2
    end
  end

  test "seated player sees private cards and can fold through the table action endpoint" do
    opponent = User.create!(name: "Соперник", email: "opponent@example.com", password: "secure-pass-123")
    @user.credit_chips!(200)
    opponent.credit_chips!(200)
    table = PokerTable.create!(name: "Heads-up", small_blind: 10, big_blind: 20, buy_in: 200)
    table.join!(@user)
    table.join!(opponent)
    hand = table.start_hand_if_ready!
    sign_in(@user)

    assert_equal @user.id, hand.state["current_player_id"]
    get table_path(table)

    assert_response :success
    assert_select ".seat-you .hole-cards .playing-card", count: 2
    assert_select ".seat-top .hole-cards .card-back", count: 2
    assert_select ".seat-you .combo-card", minimum: 1
    assert_select ".seat-top .combo-card", count: 0
    assert_select ".table-combo", count: 1
    assert_select "#turn-clock[data-limit='20000']", count: 1
    assert_select "form[action='#{table_action_path(table)}'] input[name=move][value=fold]"

    post table_action_path(table), params: { move: "fold" }
    assert_redirected_to table_path(table)
    follow_redirect!

    assert_select ".hand-result", /Соперник/ 
    assert_equal [opponent.id], hand.reload.state["winner_ids"]
    assert_equal 210, table.table_seats.find_by!(user: opponent).stack
    assert_equal 190, table.table_seats.find_by!(user: @user).stack

    post next_hand_path(table)
    assert_redirected_to table_path(table)
    next_hand = table.poker_hands.active.sole
    assert_not_equal hand.id, next_hand.id
    assert_includes [@user.id, opponent.id], next_hand.state["current_player_id"]
  end

  test "a player can earn chips, join a table, and cash out" do
    sign_in(@user)
    post solve_daily_challenge_path, params: { answer: @challenge.answer, challenge_id: @challenge.revision }
    table = PokerTable.create!(name: "Тёплый стол", small_blind: 10, big_blind: 20, buy_in: @challenge.reward_chips)

    assert_difference("TableSeat.count", 1) do
      post join_table_path(table)
    end
    assert_redirected_to table_path(table)
    follow_redirect!
    assert_select ".seat-you", /Игрок/
    assert_select ".table-page-stats", /#{@challenge.reward_chips}/
    assert_select ".header-balance strong", "0"
    assert_equal 0, @user.reload.chip_balance

    seat = @user.table_seats.active.sole
    delete leave_table_path(table)
    assert_redirected_to table_path(table)
    follow_redirect!
    assert_select ".flash-notice", /Возвращено #{@challenge.reward_chips} фишек/
    assert_equal @challenge.reward_chips, @user.reload.chip_balance
    assert_not_nil seat.reload.left_at

    get profile_path
    assert_response :success
    assert_select ".profile-stat-grid", /1/
  end

  test "joining a table with too few chips keeps the balance unchanged" do
    sign_in(@user)
    table = PokerTable.create!(name: "Дорогой стол", small_blind: 25, big_blind: 50, buy_in: 500)

    assert_no_difference("TableSeat.count") do
      post join_table_path(table)
    end
    assert_redirected_to table_path(table)
    follow_redirect!
    assert_select ".flash-alert", "Не хватает фишек для входа за этот стол."
    assert_equal 0, @user.reload.chip_balance
  end

  test "a player with exactly enough chips to raise sees the raise control" do
    opponent = User.create!(name: "Соперник", email: "exact-raise@example.com", password: "secure-pass-123")
    @user.credit_chips!(40)
    opponent.credit_chips!(40)
    table = PokerTable.create!(name: "Точный рейз", small_blind: 10, big_blind: 20, buy_in: 40)
    table.join!(@user)
    table.join!(opponent)
    hand = table.start_hand_if_ready!
    sign_in(@user)

    get table_path(table)

    assert_response :success
    assert_equal @user.id, hand.state["current_player_id"]
    assert_select "form.raise-form input[name=raise_to][min='40'][max='40']"

    post table_action_path(table), params: { move: "raise", raise_to: 40 }

    assert_redirected_to table_path(table)
    assert_equal 40, hand.reload.state["current_bet"]
    assert_equal 0, hand.state["players"].find { |player| player["user_id"] == @user.id }["stack"]
  end

  test "starting a hand without two funded players reports that it could not start" do
    @user.credit_chips!(100)
    table = PokerTable.create!(name: "Ожидающий стол", small_blind: 10, big_blind: 20, buy_in: 100)
    table.join!(@user)
    sign_in(@user)

    post next_hand_path(table)

    assert_redirected_to table_path(table)
    follow_redirect!
    assert_select ".flash-alert", "Для новой раздачи нужны два игрока со стеком."
    assert_empty table.poker_hands
  end

  test "a full table rejects another player without charging them" do
    table = PokerTable.create!(name: "Закрытый стол", small_blind: 10, big_blind: 20, buy_in: 200, max_players: 1)
    other_user = User.create!(name: "Другой", email: "other@example.com", password: "secure-pass-123")
    other_user.credit_chips!(200)
    table.join!(other_user)
    @user.credit_chips!(200)
    sign_in(@user)

    assert_no_difference("TableSeat.count") do
      post join_table_path(table)
    end
    assert_redirected_to table_path(table)
    follow_redirect!
    assert_select ".flash-alert", "За столом больше нет свободных мест."
    assert_equal 200, @user.reload.chip_balance
  end

  test "seat reactions are rate limited and never exposed to observers" do
    table = PokerTable.create!(name: "Friends", small_blind: 5, big_blind: 10, buy_in: 100)
    sign_in(@user)
    post chat_path(table), params: { body: "👏" }
    assert_response :forbidden
    @user.credit_chips!(100)
    seat = table.join!(@user)
    post chat_path(table), params: { body: "👏" }
    assert_response :no_content
    post chat_path(table), params: { body: "😎" }
    assert_response :too_many_requests
    get table_path(table)
    assert_select "[data-react]", count: 5
    assert_select "#chat-log [data-from='#{seat.id}'][data-emoji='👏']", count: 1
    assert_select "#actions-log [data-kind^='reaction']", count: 0
    observer = open_session
    observer.get table_path(table)
    assert_not_includes observer.response.body, "data-reaction-id"
  end

  private

  def sign_in(user)
    post login_path, params: { email: user.email, password: "secure-pass-123" }
  end
end