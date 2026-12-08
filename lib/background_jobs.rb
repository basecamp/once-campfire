# Runs the background jobs in a process forked from Puma, so that process shares the app's memory with Puma instead of
# loading a copy of its own. Puma stops when that process exits, and stops it first when Puma itself stops. Should Puma
# go away without stopping it, the process stops on its own.
class BackgroundJobs
  QUEUES = %w[ default transcoding ]
  POLL_INTERVAL = 0.1

  def initialize(concurrency:)
    @concurrency = concurrency
  end

  def start
    Process.warmup
    puma = Process.pid
    SqliteWalCheckpoint.around_fork { @pid = fork { run(puma) } }
    @watcher = Thread.new { stop_puma_once_exited }
  end

  def stop
    if @pid
      @stopping = true
      terminate
      @watcher.join
      @pid = nil
    end
  end

  private
    def run(puma)
      stop_once_orphaned(puma)
      ENV["FORK_PER_JOB"] = "false"

      if @concurrency > 1
        run_pool
      else
        run_worker
      end
    end

    # One worker for every queue: a pool's master would only add a process. A video being transcoded holds up the
    # other jobs until it's done.
    def run_worker
      after_fork

      worker = Resque::Worker.new(*QUEUES)
      worker.graceful_term = true
      worker.work POLL_INTERVAL
    end

    def run_pool
      require "resque/pool"

      ENV["JOB_CONCURRENCY"] = @concurrency.to_s
      ENV["INTERVAL"] = POLL_INTERVAL.to_s
      Resque::Pool.term_behavior = "graceful_worker_shutdown_and_wait"
      Resque::Pool.after_prefork { after_fork }
      Resque::Pool.run
    end

    def stop_once_orphaned(puma)
      Thread.new do
        sleep 1 while Process.ppid == puma
        Process.kill "TERM", Process.pid
      end
    end

    def after_fork
      ActiveRecord::Base.establish_connection
      Resque.redis.client.close
      SqliteWalCheckpoint.start
    end

    # Puma's cluster master reaps every child of its own, so this one may be gone without a status to collect
    def stop_puma_once_exited
      sleep 1 until exited?

      unless @stopping
        Rails.logger.error "Background jobs exited, stopping Puma"
        Process.kill "TERM", Process.pid
      end
    end

    def exited?
      Process.waitpid(@pid, Process::WNOHANG)
    rescue Errno::ECHILD
      true
    end

    def terminate
      Process.kill "TERM", @pid
    rescue Errno::ESRCH
    end
end
