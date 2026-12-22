class TableSeat < ApplicationRecord
  class AlreadyCashedOutError < StandardError; end

  belongs_to :poker_table
  belongs_to :user

  scope :active, -> { where(left_at: nil) }

  validates :stack, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validates :user_id, uniqueness: { conditions: -> { where(left_at: nil) } }, if: -> { left_at.nil? }

  AFK_LIMIT = 2

  def away?
    missed_turns >= AFK_LIMIT
  end

  GRACE = 2.minutes
  before_create { self.seen_at = Time.current }

  def self.release_expired!
    cutoff = GRACE.ago
    active.where("seen_at < ?", cutoff).order(:seen_at).limit(30).pluck(:id, :poker_table_id).each do |id, table_id|
      PokerTable.find(table_id).release_seat!(id, expired_before: cutoff)
    end
  end

  class RebuyError < StandardError; end

  def rebuy!(amount, version:)
    raise RebuyError, "Введите целое число фишек больше нуля." unless amount.is_a?(Integer) && amount.positive?
    poker_table.with_lock do
      lock!
      if left_at? || !poker_table.active? || seen_at < GRACE.ago
        raise RebuyError, "Место больше не активно. Займите место заново."
      end
      raise RebuyError, "Эта докупка уже обработана. Проверьте стек." unless version == rebuy_version.to_s
      raise RebuyError, "Слишком большая сумма." if amount + stack + pending_rebuy > 2_147_483_647

      hand = poker_table.poker_hands.active.first
      waiting = hand && hand.state.fetch("players").any? { |p| p["seat_id"] == id }
      user.debit_chips!(amount)
      update!(stack: waiting ? stack : stack + amount,
              pending_rebuy: waiting ? pending_rebuy + amount : 0,
              rebuy_version: rebuy_version + 1, seen_at: Time.current)
      suffix = waiting ? " после раздачи" : ""
      poker_table.record!("rebuy", "#{user.name} · докупка +#{amount} ◈#{suffix}")
      waiting ? :queued : :applied
    end
  end

  def cash_out!
    with_lock do
      raise AlreadyCashedOutError, "Seat has already been cashed out" if left_at?

      amount = stack + pending_rebuy
      transaction do
        user.credit_chips!(amount) if amount.positive?
        update!(stack: 0, pending_rebuy: 0, left_at: Time.current)
      end
      amount
    end
  end
end
