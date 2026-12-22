class TurnTimeoutJob < ActiveJob::Base
  def perform(hand_id)
    hand = PokerHand.active.find_by(id: hand_id)
    hand&.expire_turn! if hand&.turn_expired?
  end
end
