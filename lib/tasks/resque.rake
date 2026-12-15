require "resque/tasks"

task "resque:setup" do
  require_relative "../../config/environment"
end
