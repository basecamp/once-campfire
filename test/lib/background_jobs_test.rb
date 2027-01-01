require "test_helper"
require "background_jobs"

class BackgroundJobsTest < ActiveSupport::TestCase
  test "every job's queue is worked, and emails after the others" do
    Rails.autoloaders.main.eager_load_dir Rails.root.join("app/jobs").to_s

    assert_equal [ [ "default", "email" ], [ "transcoding" ] ], pooled_queues
    assert_equal [ "default", "email" ], BackgroundJobs::QUEUES
    assert_empty ApplicationJob.descendants.map { it.new.queue_name }.uniq - pooled_queues.flatten
  end

  private
    def pooled_queues
      config = Rails.root.join("config/resque-pool.yml").read.sub('ENV.fetch("JOB_CONCURRENCY")', "1")
      YAML.load(ERB.new(config).result).keys.map { it.split(",") }
    end
end
