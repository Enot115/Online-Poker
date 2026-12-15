require "test_helper"

class OnlinePresenceTest < ActiveSupport::TestCase
  setup do
    OnlinePresence.reset!
  end

  teardown do
    OnlinePresence.reset!
  end

  test "counts unique users across multiple WebSocket connections" do
    assert_equal [1, true], OnlinePresence.connect(user_id: 1, connection_id: "first")
    assert_equal [1, false], OnlinePresence.connect(user_id: 1, connection_id: "second")
    assert_equal [2, true], OnlinePresence.connect(user_id: 2, connection_id: "third")
    assert_equal 2, OnlinePresence.online_count

    assert_equal [2, false], OnlinePresence.disconnect(user_id: 1, connection_id: "first")
    assert_equal [1, true], OnlinePresence.disconnect(user_id: 1, connection_id: "second")
    assert_equal 1, OnlinePresence.online_count
  end

  test "expires connections that stop sending heartbeats" do
    travel_to(Time.current) do
      OnlinePresence.connect(user_id: 1, connection_id: "first")

      travel OnlinePresence::LEASE_SECONDS.seconds + 1

      assert_equal 0, OnlinePresence.online_count
    end
  end

  test "a heartbeat renews the connection lease" do
    travel_to(Time.current) do
      OnlinePresence.connect(user_id: 1, connection_id: "first")
      travel 20.seconds

      assert_equal [1, false], OnlinePresence.heartbeat(user_id: 1, connection_id: "first")

      travel 20.seconds

      assert_equal 1, OnlinePresence.online_count
    end
  end
end
