require "test_helper"

class BootScriptTest < ActiveSupport::TestCase
  # Stands in for a Procfile process: records when it starts, when it's asked to stop, and how many TERMs it got by the
  # time it exits. Exits on its own once exit-NAME exists, and leaves an orphan that exits 0.1 s later once orphan-NAME
  # exists.
  FAKE_PROCESS = <<~RUBY
    name, stop_delay = ARGV
    terms = 0
    orphaned = false
    trap("TERM") { terms += 1 }

    record = ->(file, line) { File.open(file, "a") { |io| io.puts line } }
    record.call "pids", Process.pid
    record.call "events", "\#{name} started"

    until terms > 0 || File.exist?("exit-\#{name}")
      if !orphaned && File.exist?("orphan-\#{name}")
        orphaned = true
        Process.wait fork { record.call "orphans", fork { sleep 0.1 }; exit! }
      end
      sleep 0.01
    end

    if terms > 0
      record.call "events", "\#{name} stopping"
      sleep stop_delay.to_f
    end
    record.call "events", "\#{name} stopped"
    record.call "events", "\#{name} got \#{terms} TERM"
  RUBY

  # In a container bin/boot is PID 1, which adopts orphans. A subreaper adopts them the same way.
  ADOPTING_ORPHANS = <<~RUBY
    require "fiddle"
    PR_SET_CHILD_SUBREAPER = 36
    prctl = Fiddle::Function.new(Fiddle::Handle::DEFAULT["prctl"], [ Fiddle::TYPE_INT ] + [ Fiddle::TYPE_LONG ] * 4, Fiddle::TYPE_INT)
    prctl.call(PR_SET_CHILD_SUBREAPER, 1, 0, 0, 0).zero? or abort "prctl failed"
    exec RbConfig.ruby, *ARGV
  RUBY

  # As if started by a parent that ignores SIGCHLD, which exec keeps
  IGNORING_SIGCHLD = <<~RUBY
    trap("CLD", "IGNORE")
    exec RbConfig.ruby, *ARGV
  RUBY

  test "stops redis once the processes that use it have exited" do
    events = boot({ redis: 0, web: 0.2, workers: 0.4 }) { |pid| Process.kill "TERM", pid }

    assert_before events, "web stopped", "redis stopping"
    assert_before events, "workers stopped", "redis stopping"
  end

  test "asks each process to stop only once while the others exit" do
    events = boot({ redis: 0, web: 0, workers: 0.5 }) { |pid| Process.kill "TERM", pid }

    assert_includes events, "workers got 1 TERM"
    assert_includes events, "redis got 1 TERM"
  end

  test "stops the others, redis last, when one process exits on its own" do
    events = boot({ redis: 0, web: 0, workers: 0.2 }) { |pid, dir| FileUtils.touch File.join(dir, "exit-web") }

    assert_includes events, "web got 0 TERM"
    assert_before events, "workers stopped", "redis stopping"
  end

  test "stops the others when redis exits on its own" do
    events = boot({ redis: 0, web: 0, workers: 0 }) { |pid, dir| FileUtils.touch File.join(dir, "exit-redis") }

    assert_includes events, "redis got 0 TERM"
    assert_includes events, "web got 1 TERM"
    assert_includes events, "workers got 1 TERM"
  end

  test "stops the others when one process exits on its own, though started with SIGCHLD ignored" do
    events = boot({ redis: 0, web: 0, workers: 0 }, wrapper: IGNORING_SIGCHLD) { |pid, dir| FileUtils.touch File.join(dir, "exit-workers") }

    assert_includes events, "workers got 0 TERM"
    assert_includes events, "web got 1 TERM"
    assert_includes events, "redis got 1 TERM"
  end

  test "stops in the same order when a terminal's Ctrl-C reaches its whole process group" do
    events = boot({ redis: 0, web: 0.2, workers: 0.4 }) { |pid| Process.kill "INT", -pid }

    assert_before events, "web stopped", "redis stopping"
    assert_before events, "workers stopped", "redis stopping"
  end

  test "keeps its processes running when an orphan it adopted exits" do
    skip "adopting orphans outside PID 1 needs Linux and fiddle" unless RUBY_PLATFORM.include?("linux") && fiddle?

    events = boot({ redis: 0, web: 0, workers: 0 }, wrapper: ADOPTING_ORPHANS) do |pid, dir|
      FileUtils.touch File.join(dir, "orphan-web")
      assert wait_until { lines_in(dir, "orphans").any? }, "no orphan was left"
      orphan = lines_in(dir, "orphans").first.to_i

      assert wait_until { [ "Z", nil ].include?(state_of(orphan)) }, "the orphan didn't exit"
      sleep 0.2
      assert_empty lines_in(dir, "events").grep(/stopping/), "the orphan's exit stopped the processes"
      assert wait_until { state_of(orphan).nil? }, "the orphan was left a zombie"

      Process.kill "TERM", pid
    end

    assert_includes events, "web got 1 TERM"
    assert_before events, "workers stopped", "redis stopping"
  end

  private
    def assert_before(events, earlier, later)
      assert_includes events, earlier
      assert_includes events, later
      assert_operator events.index(earlier), :<, events.index(later), "#{earlier.inspect} should come before #{later.inspect} in #{events}"
    end

    def boot(stop_delays, wrapper: nil)
      Dir.mktmpdir do |dir|
        File.write File.join(dir, "fake_process.rb"), FAKE_PROCESS
        File.write File.join(dir, "Procfile"), stop_delays.map { |name, delay|
          "#{name}: exec #{RbConfig.ruby} fake_process.rb #{name} #{delay}"
        }.join("\n")

        command = [ RbConfig.ruby, *([ "-e", wrapper ] if wrapper), Rails.root.join("bin/boot").to_s ]
        pid = Bundler.with_unbundled_env { Process.spawn(*command, chdir: dir, pgroup: true) }

        exited = false
        begin
          assert wait_until { lines_in(dir, "events").count { |event| event.end_with?(" started") } == stop_delays.size }, "processes didn't start"
          yield pid, dir
          exited = wait_until { Process.wait(pid, Process::WNOHANG) }
          assert exited, "bin/boot didn't exit"

          lines_in(dir, "events")
        ensure
          # Once bin/boot has exited it has reaped every process; otherwise they're left to kill
          kill_all [ pid, *lines_in(dir, "pids").map(&:to_i) ] unless exited
        end
      end
    end

    def fiddle?
      Bundler.with_unbundled_env { system(RbConfig.ruby, "-e", "require 'fiddle'", err: File::NULL) }
    end

    def lines_in(dir, name)
      path = File.join(dir, name)
      File.exist?(path) ? File.readlines(path, chomp: true) : []
    end

    # The process's state letter from /proc ("Z" for a zombie), or nil once it's gone
    def state_of(pid)
      File.read("/proc/#{pid}/stat")[/\) (\w)/, 1]
    rescue Errno::ENOENT
      nil
    end

    def wait_until(timeout: 10)
      deadline = Time.now + timeout
      until (result = yield) || Time.now > deadline
        sleep 0.01
      end
      result
    end

    def kill_all(pids)
      pids.each do |pid|
        Process.kill "KILL", pid
      rescue Errno::ESRCH
      end
      Process.wait pids.first
    rescue Errno::ECHILD
    end
end
