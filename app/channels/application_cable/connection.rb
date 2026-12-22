module ApplicationCable
  class Connection < ActionCable::Connection::Base
    PRESENCE_HEARTBEAT_INTERVAL_SECONDS = 15

    identified_by :current_user

    attr_reader :presence_connection_id

    def connect
      session = cookies.encrypted["_online_poker_session"]
      self.current_user = User.find_by(id: session&.[]("user_id"), blocked: false)
      @presence_connection_id = SecureRandom.uuid if current_user
      OnlinePresence.connect(user_id: current_user.id, connection_id: presence_connection_id) if current_user
      @presence_announced = false
    end

    def beat
      super
      return unless current_user

      now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      return if @presence_heartbeat_at && now - @presence_heartbeat_at < PRESENCE_HEARTBEAT_INTERVAL_SECONDS

      count, changed = OnlinePresence.heartbeat(
        user_id: current_user.id,
        connection_id: presence_connection_id
      )
      if changed || !@presence_announced
        OnlinePresence.broadcast_count(count)
        @presence_announced = true
      end
      @presence_heartbeat_at = now
    end

    def disconnect
      return unless current_user

      count, changed = OnlinePresence.disconnect(
        user_id: current_user.id,
        connection_id: presence_connection_id
      )
      OnlinePresence.broadcast_count(count) if changed
    end
  end
end