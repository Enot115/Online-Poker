class TableSeat < ApplicationRecord
  class AlreadyCashedOutError < StandardError; end

  belongs_to :poker_table
  belongs_to :user

  scope :active, -> { where(left_at: nil) }

  validates :stack, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validates :user_id, uniqueness: { conditions: -> { where(left_at: nil) } }, if: -> { left_at.nil? }

  GRACE = 2.minutes
  before_create { self.seen_at = Time.current }

  def self.release_expired!
    cutoff = GRACE.ago
    active.where("seen_at < ?", cutoff).order(:seen_at).limit(30).pluck(:id, :poker_table_id).each do |id, table_id|
      PokerTable.find(table_id).release_seat!(id, expired_before: cutoff)
    end
  end

  def cash_out!
    with_lock do
      raise AlreadyCashedOutError, "Seat has already been cashed out" if left_at?

      amount = stack
      transaction do
        user.credit_chips!(amount) if amount.positive?
        update!(stack: 0, left_at: Time.current)
      end
      amount
    end
  end
end
