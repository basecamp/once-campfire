require "puma/plugin"

# Enqueues the sweeps for email that's due. Resque can't schedule jobs by itself, and a scheduler process would hold
# another copy of the app. Each container's web server enqueues them, which is fine: each sweep claims what it sends.
Puma::Plugin.create do
  def start(launcher)
    in_background { every(5.minutes) { EmailNotification.deliver_all_later } }
    in_background { every(15.minutes) { EmailDigest.deliver_all_later } }
  end

  private
    def every(interval)
      loop do
        sleep interval
        Rails.application.executor.wrap { yield }
      rescue => error
        Rails.error.report(error)
      end
    end
end
