class TableInvite < ApplicationRecord
  belongs_to :user
  belongs_to :poker_table
  after_create_commit do
    Turbo::StreamsChannel.broadcast_update_to(user, :club, target: "club-news",
      html: "Приглашение за стол")
  end
end
