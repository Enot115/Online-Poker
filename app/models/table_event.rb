class TableEvent < ApplicationRecord
  belongs_to :poker_table
  REACTIONS = %w[😂 😎 😡 ❤️ 👏].freeze

  def chat?
    kind == "chat" || kind.start_with?("reaction:")
  end

  after_create_commit do
    # Broadcast only a revision. Each browser fetches its own authorized view.
    Turbo::StreamsChannel.broadcast_update_to(poker_table, :changes,
      target: "table-pulse", html: id.to_s)
    if kind.in?(%w[join leave create])
      Turbo::StreamsChannel.broadcast_update_to("lobby", target: "lobby-pulse", html: id.to_s)
    end
  rescue StandardError => e
    Rails.logger.warn("Table notification failed: #{e.class}")
  end
end
