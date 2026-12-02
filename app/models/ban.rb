class Ban < ApplicationRecord
  belongs_to :user

  validate :ip_address_is_public

  def self.banned?(ip_address)
    exists?(ip_address: ip_address)
  end

  def self.public_address?(ip_address)
    ip = IPAddr.new(ip_address)
    !(ip.loopback? || ip.private? || ip.link_local?)
  end

  private
    def ip_address_is_public
      unless self.class.public_address?(ip_address)
        errors.add(:ip_address, "cannot be a private or internal IP address")
      end
    rescue IPAddr::InvalidAddressError
      errors.add(:ip_address, "is not a valid IP address")
    end
end
