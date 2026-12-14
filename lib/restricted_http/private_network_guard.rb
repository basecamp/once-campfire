require "surfguard"

module RestrictedHTTP
  class Violation < StandardError; end

  # The address policy lives in the surfguard gem so this app, Basecamp, HEY and
  # Fizzy classify "internal" the same way instead of each keeping a copy that
  # drifts. The callers here hand a bare hostname in and pin the address that
  # comes back, so this stays a hostname-in, address-out shim.
  module PrivateNetworkGuard
    extend self

    IPV4_EMBEDDING_NETWORKS = %w[ ::/96 ::ffff:0:0/96 ::ffff:0:0:0/96 64:ff9b::/96 ].map { |cidr| IPAddr.new(cidr) }

    # A hostname that resolves to nothing (NXDOMAIN, timeout, empty answer)
    # raises Surfguard::Unresolvable, which we let propagate as a lookup failure
    # -- the same way the old Resolv.getaddress guard raised Resolv::ResolvError,
    # and the callers here already treat it as a fetch failure. The Violation is
    # reserved for a host that resolves to a blocked address (an empty list back
    # from resolve_public_ips), so a transient DNS miss is never misreported as
    # an SSRF attempt.
    def resolve(hostname)
      Surfguard.resolve_public_ips(hostname, policy: Rails.configuration.x.outbound_policy).first or
        raise Violation.new("Attempt to access private IP via #{hostname}")
    end

    def private_ip?(ip)
      Surfguard.blocked_address?(ip, policy: Rails.configuration.x.outbound_policy)
    end

    # For a host that may be private, such as an administrator's own bot, refuse only
    # the networks the deployment denies, and return the address to connect to.
    def resolve_undenied(hostname, port, timeout:)
      addresses = Addrinfo.getaddrinfo(hostname, port, nil, :STREAM, timeout: timeout).map(&:ip_address).uniq
      ipv4, ipv6 = addresses.reject { |ip| denied_ip?(ip) }.partition { |ip| IPAddr.new(ip).ipv4? }

      (ipv4 + ipv6).first or raise Violation.new("Attempt to access a denied network via #{hostname}")
    end

    private
      def denied_ip?(ip)
        address = IPAddr.new(ip)
        [ address, embedded_ipv4(address) ].compact.any? { |candidate| Rails.configuration.x.outbound_policy.denied?(candidate) }
      end

      def embedded_ipv4(address)
        # :: and ::1 are IPv6's own unspecified and loopback addresses, not IPv4-compatible ones.
        if address.ipv6? && address.to_i > 1 && IPV4_EMBEDDING_NETWORKS.any? { |network| network.include?(address) }
          IPAddr.new(address.to_i & 0xffffffff, Socket::AF_INET)
        end
      end
  end
end
