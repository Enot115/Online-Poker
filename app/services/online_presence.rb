class OnlinePresence
  LEASE_SECONDS = 45
  CONNECTIONS_KEY = "mathpoker:online:connections"
  LAST_COUNT_KEY = "mathpoker:online:last_count"

  UPDATE_SCRIPT = <<~LUA
    local event = ARGV[1]
    local now = tonumber(ARGV[2])
    local lease = tonumber(ARGV[3])
    local member = ARGV[4]

    if event == "connect" or event == "heartbeat" then
      redis.call("ZADD", KEYS[1], now, member)
    elseif event == "disconnect" then
      redis.call("ZREM", KEYS[1], member)
    end

    redis.call("ZREMRANGEBYSCORE", KEYS[1], "-inf", now - lease)

    local members = redis.call("ZRANGE", KEYS[1], 0, -1)
    local users = {}
    local count = 0

    for _, connection in ipairs(members) do
      local user_id = string.match(connection, "^([^:]+):")
      if user_id and not users[user_id] then
        users[user_id] = true
        count = count + 1
      end
    end

    if count > 0 then
      redis.call("EXPIRE", KEYS[1], lease * 2)
    else
      redis.call("DEL", KEYS[1])
    end

    local changed = 0
    if event ~= "count" then
      local previous = redis.call("GET", KEYS[2])
      if not previous or tonumber(previous) ~= count then
        changed = 1
      end
      redis.call("SET", KEYS[2], count, "EX", lease * 2)
    end

    return { count, changed }
  LUA

  class << self
    def connect(user_id:, connection_id:)
      update("connect", user_id:, connection_id:)
    end

    def heartbeat(user_id:, connection_id:)
      update("heartbeat", user_id:, connection_id:)
    end

    def disconnect(user_id:, connection_id:)
      update("disconnect", user_id:, connection_id:)
    end

    def online_count
      if redis_backend?
        result = redis.eval(
          UPDATE_SCRIPT,
          keys: [CONNECTIONS_KEY, LAST_COUNT_KEY],
          argv: ["count", current_time, LEASE_SECONDS, ""]
        )
        result.first.to_i
      else
        memory_mutex.synchronize do
          prune_memory_connections
          memory_connections.values.map { |connection| connection[:user_id] }.uniq.size
        end
      end
    end

    def broadcast_count(count)
      Turbo::StreamsChannel.broadcast_replace_to(
        "online_presence",
        target: "online-user-count",
        partial: "online_presence/count",
        locals: { count: }
      )
    end

    def reset!
      memory_mutex.synchronize do
        memory_connections.clear
        @last_memory_count = nil
      end
    end

    private

    def update(event, user_id:, connection_id:)
      if redis_backend?
        result = redis.eval(
          UPDATE_SCRIPT,
          keys: [CONNECTIONS_KEY, LAST_COUNT_KEY],
          argv: [event, current_time, LEASE_SECONDS, "#{user_id}:#{connection_id}"]
        )
        [result[0].to_i, result[1].to_i == 1]
      else
        update_memory(event, user_id:, connection_id:)
      end
    end

    def update_memory(event, user_id:, connection_id:)
      memory_mutex.synchronize do
        prune_memory_connections
        token = "#{user_id}:#{connection_id}"
        if event == "disconnect"
          memory_connections.delete(token)
        else
          memory_connections[token] = { user_id:, last_seen_at: current_time }
        end

        count = memory_connections.values.map { |connection| connection[:user_id] }.uniq.size
        changed = @last_memory_count != count
        @last_memory_count = count
        [count, changed]
      end
    end

    def prune_memory_connections
      cutoff = current_time - LEASE_SECONDS
      memory_connections.delete_if { |_token, connection| connection[:last_seen_at] <= cutoff }
    end

    def memory_connections
      @memory_connections ||= {}
    end

    def memory_mutex
      @memory_mutex ||= Mutex.new
    end

    def current_time
      Time.now.to_f
    end

    def redis_backend?
      Rails.env.production?
    end

    def redis
      @redis ||= Redis.new(url: ENV.fetch("REDIS_URL"))
    end
  end
end
