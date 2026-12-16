require File.expand_path("../config/environment", File.dirname(__FILE__))

# Puma can serve each request in a thread from an internal thread pool.
# The `threads` method setting takes two numbers: a minimum and maximum.
# Any libraries that use thread pools should be configured to match
# the maximum value specified for Puma. Default is set to 5 threads for minimum
# and maximum; this matches the default thread size of Active Record.
#
max_threads_count = ENV.fetch("RAILS_MAX_THREADS") { 5 }
min_threads_count = ENV.fetch("RAILS_MIN_THREADS") { max_threads_count }
threads min_threads_count, max_threads_count

# Specifies the `worker_timeout` threshold that Puma will use to wait before
# terminating a worker in development environments.
#
worker_timeout 3600 if ENV.fetch("RAILS_ENV", "development") == "development"

# Bind http listener.
PORT=ENV.fetch("PORT", 3000)
bind "tcp://0.0.0.0:#{PORT}"

# Specifies the `environment` that Puma will run in.
#
environment ENV.fetch("RAILS_ENV") { "development" }

# Specifies the `pidfile` that Puma will use.
pidfile ENV.fetch("PIDFILE") { "tmp/pids/server.pid" }

# Specifies the number of `workers` to boot in clustered mode.
# Workers are forked web server processes. If using threads and workers together
# the concurrency of the application would be max `threads` * `workers`.
# Workers do not work on JRuby or Windows (both of which do not support
# processes).
#
# Count the CPUs this container may use: its CPU quota when it has one (ONCE's
# CPU limit, `docker run --cpus`), otherwise every CPU it can see.
web_concurrency =
  case ENV["WEB_CONCURRENCY"]
  when nil, "" then (Concurrent.available_processor_count * 0.666).ceil
  when "auto"  then Concurrent.available_processor_count.to_i # As Puma reads it
  else Integer(ENV["WEB_CONCURRENCY"])
  end

job_concurrency = Integer(ENV.fetch("JOB_CONCURRENCY") { (Concurrent.available_processor_count * 0.5).ceil })

# Use the `preload_app!` method when specifying a `workers` number.
# This directive tells Puma to first boot the application and load code
# before forking the application. This takes advantage of Copy On Write
# process behavior so workers use less memory.
#
# preload_app!

# Allow puma to be restarted by `bin/rails restart` command.
plugin :tmp_restart

# Enqueue the sweeps that send email notifications and digests
require_relative "../lib/puma/plugin/recurring_jobs"
plugin :recurring_jobs

# Reset all membership connections
Membership.disconnect_all

# One process runs without a cluster: a master beside a single worker would only hold another copy of the app.
# Puma would otherwise take its worker count from WEB_CONCURRENCY itself, hence the explicit 0.
if web_concurrency > 1
  workers web_concurrency
else
  workers 0
end

# Initializer starts a contender in this process. Stop before fork so workers
# do not inherit the flock; each worker starts its own contender. Single-process
# mode never forks, so the initializer's contender keeps running.
before_fork { SqliteWalCheckpoint.stop }
before_worker_boot { SqliteWalCheckpoint.start }

# Compact the master's heap and free its empty pages once before forking, so
# workers start smaller and keep more of their memory shared with the master.
before_fork { Process.warmup }

if Rails.configuration.active_job.queue_adapter == :resque
  # Started while Puma reads this file, so the job process inherits none of the sockets and pipes Puma opens later
  background_jobs = BackgroundJobs.new(concurrency: job_concurrency)
  background_jobs.start

  before_restart { background_jobs.stop }
  after_stopped { background_jobs.stop }
end

Signal.trap :SIGPROF do
  Thread.list.each do |t|
    puts t
    puts t.backtrace
    puts
  end
end
