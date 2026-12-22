class PokerTable < ApplicationRecord
  class TableFullError < StandardError; end
  class AlreadySeatedError < StandardError; end

  has_many :table_seats, dependent: :destroy
  has_many :players, through: :table_seats, source: :user
  has_many :poker_hands, dependent: :destroy

  belongs_to :owner, class_name: "User", optional: true
  has_many :table_events
  scope :visible_to, ->(user) {
    public_tables = where(owner_id: nil)
    user ? public_tables.or(where(owner: user)).or(where(id: TableInvite.where(user: user).select(:poker_table_id))) : public_tables
  }

  def record!(kind, text)
    table_events.create!(kind:, body: text)
  end

  scope :open, -> { where(active: true) }

  validates :name, presence: true
  validates :small_blind, :big_blind, :buy_in, :max_players,
    numericality: { only_integer: true, greater_than: 0 }
  validate :big_blind_is_at_least_small_blind
  validate :buy_in_covers_big_blind

  class InvalidBuyIn < StandardError; end
  TIMES = [10, 15, 20, 30, 45, 60].freeze
  BLINDS = [10, 20, 50, 100, 200].freeze
  validates :turn_seconds, inclusion: { in: TIMES }
  validates :max_buy_in, numericality: { only_integer: true, greater_than_or_equal_to: :buy_in, less_than_or_equal_to: 1_000_000 }, allow_nil: true

  def link_purpose
    "club-invite-#{link_version}"
  end

  def join!(user, amount: nil)
    with_lock do
      raise ActiveRecord::RecordNotFound, "Table is not active" unless active?
      # Competing joins lock different tables but share the same user row.
      user.lock!
      raise ActiveRecord::RecordNotFound if user.blocked?
      amount ||= buy_in
      raise InvalidBuyIn unless amount.is_a?(Integer) && amount.between?(buy_in, max_buy_in || buy_in)
      raise AlreadySeatedError if TableSeat.active.exists?(user_id: user.id)
      raise TableFullError, "Table is full" if table_seats.active.count >= max_players

      transaction do
        user.debit_chips!(amount)
        table_seats.create!(user:, stack: amount).tap { record!("join", "#{user.name} занял место") }
      end
    end
  end

  # All exits share the same lock order as moves. A delayed request can only
  # release the exact seat it came from, never a later buy-in.
  def release_seat!(seat_id, expired_before: nil)
    with_lock do
      seat = table_seats.active.lock.find_by(id: seat_id)
      next unless seat
      next if expired_before && seat.seen_at >= expired_before

      hand = poker_hands.active.lock.first
      if hand && hand.state["players"].any? { |p| p["seat_id"] == seat.id }
        result = TexasHoldem.new(table: self, seats: []).depart(hand.state, seat.id)
        hand.store_result!(result)
      end
      amount = seat.reload.cash_out!
      record!("leave", "#{seat.user.name} покинул стол")
      amount
    end
  end

  def start_hand_if_ready!
    PokerHand.start_for!(self)
  end

  private

  def big_blind_is_at_least_small_blind
    return unless small_blind && big_blind && big_blind < small_blind

    errors.add(:big_blind, "must be greater than or equal to the small blind")
  end

  def buy_in_covers_big_blind
    return unless buy_in && big_blind && buy_in < big_blind

    errors.add(:buy_in, "must be at least the big blind")
  end
end
