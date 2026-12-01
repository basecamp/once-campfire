namespace :dev do
  desc "Toggle email in development"
  task :email do
    toggle_file = Rails.root.join("tmp/email-dev.txt")
    FileUtils.mkdir_p toggle_file.dirname

    if toggle_file.exist?
      toggle_file.delete
      puts "Development mode is no longer sending email."
    else
      FileUtils.touch toggle_file
      puts "Development mode is now sending email. Read it at http://localhost:3000/mailbin"
    end

    FileUtils.touch Rails.root.join("tmp/restart.txt")
  end
end
