require "test_helper"

class ApplicationCable::ConnectionTest < ActionCable::Connection::TestCase
  tests ApplicationCable::Connection
  include ActionCable::TestHelper

  setup do
    @user = User.create!(name: "Игрок", email: "cable@example.com", password: "secure-pass-123")
    OnlinePresence.reset!
  end

  teardown do
    OnlinePresence.reset!
  end

  test "identifies a signed-in user from the encrypted session cookie" do
    cookies.encrypted["_online_poker_session"] = { value: { "user_id" => @user.id } }

    connect

    assert_equal @user, connection.current_user
    assert_equal 1, OnlinePresence.online_count

    connection.disconnect

    assert_equal 0, OnlinePresence.online_count
  end

  test "allows guests to connect without counting them as online" do
    connect

    assert_nil connection.current_user
    assert_nil connection.presence_connection_id
    assert_equal 0, OnlinePresence.online_count
  end

  test "broadcasts updated presence after the WebSocket heartbeat" do
    cookies.encrypted["_online_poker_session"] = { value: { "user_id" => @user.id } }
    connect
    connection.define_singleton_method(:transmit) { |**_message| }

    messages = capture_broadcasts("online_presence") { connection.beat }

    assert_equal 1, messages.size
    assert_match(/online-user-count/, messages.first)
    assert_match(/Онлайн/, messages.first)
  end
end
