require "test_helper"

class AccountSessionsTest < ActionDispatch::IntegrationTest
  setup do
    @table = PokerTable.create!(name: "Тестовый стол", small_blind: 10, big_blind: 20, buy_in: 200)
  end

  test "registration creates an account and keeps it logged in after navigation" do
    assert_difference("User.count", 1) do
      post registration_path, params: {
        user: {
          name: "Алексей",
          email: "player@example.com",
          password: "secure-pass-123",
          password_confirmation: "secure-pass-123"
        }
      }
    end

    assert_redirected_to root_path
    follow_redirect!
    assert_response :success
    assert_select ".status-line", "Вы авторизованы"
  end

  test "registration displays a validation error for an invalid email" do
    assert_no_difference("User.count") do
      post registration_path, params: {
        user: {
          name: "Алексей",
          email: "not-an-email",
          password: "secure-pass-123",
          password_confirmation: "secure-pass-123"
        }
      }
    end

    assert_response :unprocessable_entity
    assert_select ".form-errors", "Email имеет неверный формат"
  end

  test "authentication forms reload the page to refresh the WebSocket session" do
    get login_path
    assert_select "form.auth-form[data-turbo='false']"

    get registration_path
    assert_select "form.auth-form[data-turbo='false']"
  end

  test "login persists through refresh and logout ends the session" do
    user = User.create!(name: "Мария", email: "maria@example.com", password: "secure-pass-123")

    post login_path, params: { email: user.email, password: "secure-pass-123" }
    assert_redirected_to root_path
    get root_path
    assert_select ".status-line", "Вы авторизованы"

    delete logout_path
    assert_redirected_to root_path
    get root_path
    assert_select ".status-line", "Вы не вошли в аккаунт"
  end

  test "login cookie expires with the browser session" do
    user = User.create!(name: "Мария", email: "maria@example.com", password: "secure-pass-123")

    post login_path, params: { email: user.email, password: "secure-pass-123" }

    session_cookie = Array(response.headers["Set-Cookie"]).find do |cookie|
      cookie.start_with?("_online_poker_session=")
    end
    assert session_cookie, "expected the session cookie to be set"
    assert_no_match(/(?:expires|max-age)=/i, session_cookie)
  end

  test "invalid credentials do not create an authenticated session" do
    post login_path, params: { email: "nobody@example.com", password: "wrong-password" }

    assert_response :unprocessable_entity
    assert_select ".flash-alert", "Неверный email или пароль."
  end

  test "guests can view a table without seeing player cards or actions" do
    get table_path(@table)

    assert_response :success
    assert_select ".poker-table"
    assert_select ".observer-prompt"
    assert_select ".observer-prompt a[href='#{login_path}']", "Войти"
    assert_select ".observer-prompt a[href='#{registration_path}']", "Регистрация"
    assert_select ".seat-you", false
    assert_select ".hole-cards", false
    assert_select ".game-actions", false
    assert_select ".turn-banner", false
    assert_select ".players-panel .player-line-you", false
  end

  test "signed-in users can see how to join an open table" do
    user = User.create!(name: "Мария", email: "maria@example.com", password: "secure-pass-123")
    user.credit_chips!(@table.buy_in)
    post login_path, params: { email: user.email, password: "secure-pass-123" }

    get table_path(@table)

    assert_response :success
    assert_select "form[action='#{join_table_path(@table)}']"
    assert_select ".seat-you", false
    assert_select ".game-actions", false
  end

  test "lobby and core prototype screens render" do
    leader = User.create!(name: "Лидер", email: "leader@example.com", password: "secure-pass-123")
    leader.credit_chips!(1_250)
    DailyChallenge.create!(
      title: "Разминка перед игрой",
      prompt: '\int_0^1\left(4x^3+2x\right)\,dx',
      answer: "2",
      reward_chips: 100,
      active_on: Date.current,
      hour: Time.current.hour
    )

    get root_path
    assert_response :success
    assert_select ".lobby-grid"
    assert_select "#online-user-count", /Онлайн\s+0/
    assert_select "turbo-cable-stream-source[channel='Turbo::StreamsChannel']"
    assert_select "turbo-frame#leaderboard .leaderboard-entry", text: /Лидер/
    assert Rails.application.routes.routes.any? { |route| route.path.spec.to_s == "/cable" }
    assert_select "title", "Лобби · MathPoker"
    assert_select ".brand span:last-child", "MathPoker"

    get table_path(@table)
    assert_response :success
    assert_select ".poker-table"

    get earn_chips_path
    assert_response :success
    assert_select ".problem-stage"

    get profile_path
    assert_response :success
    assert_select ".profile-overview"

    get rails_health_check_path
    assert_response :success
  end
end
