class Friendship < ApplicationRecord
  belongs_to :sender, class_name: "User"
  belongs_to :recipient, class_name: "User"
  scope :involving, ->(user) { where(sender: user).or(where(recipient: user)) }

  def self.friends(user)
    ids = involving(user).where(accepted: true).pluck(:sender_id, :recipient_id).flatten
    User.where(id: ids - [user.id]).order(:name)
  end

  after_commit do
    Turbo::StreamsChannel.broadcast_update_to(recipient, :club, target: "club-news",
      html: "Обновление в друзьях")
  end
end
