# A deployment can refuse public networks of its own, such as hosts whose firewalls admit its app servers.
Rails.application.config.x.outbound_policy =
  Surfguard::Policy.default.deny(*ENV.fetch("SURFGUARD_DENIED_NETWORKS", "").split)
