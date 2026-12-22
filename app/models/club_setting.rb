class ClubSetting < ApplicationRecord
  validates :support_url, length: { maximum: 1024 }, allow_nil: true
  validate :public_https_url

  def self.support_url
    where(id: 1).pick(:support_url)
  end

  private

  def public_https_url
    return if support_url.nil?
    uri = URI.parse(support_url)
    return if uri.is_a?(URI::HTTPS) && uri.host.present? && !uri.userinfo && uri.host.include?(".")
    errors.add(:support_url, :invalid)
  rescue URI::InvalidURIError
    errors.add(:support_url, :invalid)
  end
end
