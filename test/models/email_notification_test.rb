require "test_helper"

class EmailNotificationTest < ActiveSupport::TestCase
  include ActionMailer::TestHelper

  test "a new message records them later, unless email notifications are off" do
    assert_enqueued_with job: EmailNotification::CreateJob do
      rooms(:designers).messages.create! body: "Hello", client_message_id: "hello", creator: users(:david)
    end

    accounts(:signal).update!(settings: { email_notifications: false })
    assert_no_enqueued_jobs only: EmailNotification::CreateJob do
      rooms(:designers).messages.create! body: "Hello again", client_message_id: "again", creator: users(:david)
    end
  end

  test "recorded for the people a push would go to" do
    message = rooms(:designers).messages.create! body: "Hey #{mention_attachment_for(:kevin)}", client_message_id: "earth", creator: users(:david)

    assert_difference -> { EmailNotification.count }, +3 do
      EmailNotification.create_for(message)
    end

    assert_equal users(:jason, :jz, :kevin).sort, message.email_notifications.map(&:user).sort
    assert_equal [ rooms(:designers) ], message.email_notifications.map(&:room).uniq
  end

  test "not recorded for people who read it before the job ran" do
    message = rooms(:designers).messages.create! body: "Hey #{mention_attachment_for(:kevin)}", client_message_id: "earth", creator: users(:david)
    memberships(:jason_designers).read

    EmailNotification.create_for(message)
    assert_equal users(:jz, :kevin).sort, message.email_notifications.map(&:user).sort
  end

  test "deliver all skips people emailed within the interval" do
    users(:jason).email_notifications.create!(room: rooms(:designers), message: messages(:third), created_at: 16.minutes.ago)
    users(:jason).update!(email_notified_at: 1.hour.ago)

    assert_no_enqueued_jobs(only: EmailNotification::DeliverJob) { EmailNotification.deliver_all }

    users(:jason).update!(email_notified_at: 3.hours.ago)
    assert_enqueued_jobs(1, only: EmailNotification::DeliverJob) { EmailNotification.deliver_all }
  end

  test "not recorded for people in the room, who turned them off, or without an email address" do
    memberships(:jason_designers).present
    users(:jz).update!(settings: { email_notifications: false })
    users(:kevin).update_columns(email_address: nil)
    message = rooms(:designers).messages.create! body: "Hey #{mention_attachment_for(:kevin)}", client_message_id: "earth", creator: users(:david)

    assert_no_difference -> { EmailNotification.count } do
      EmailNotification.create_for(message)
    end
  end

  test "not recorded when the account turned them off or email isn't set up" do
    message = messages(:third)

    accounts(:signal).update!(settings: { email_notifications: false })
    assert_no_difference(-> { EmailNotification.count }) { EmailNotification.create_for(message) }

    accounts(:signal).update!(settings: { email_notifications: true })
    ActionMailer::Base.perform_deliveries = false
    assert_no_difference(-> { EmailNotification.count }) { EmailNotification.create_for(message) }
  ensure
    ActionMailer::Base.perform_deliveries = true
  end

  test "opening the room takes back its notifications" do
    memberships(:jason_designers, :jason_watercooler).each { it.update!(unread_at: 1.hour.ago) }
    EmailNotification.create_for(messages(:third))
    EmailNotification.create_for(messages(:fourth))

    memberships(:jason_designers).present

    assert_empty users(:jason).email_notifications.where(room: rooms(:designers))
    assert_not_empty users(:jason).email_notifications.where(room: rooms(:watercooler))
  end

  test "deliver all sends to the people whose oldest notification has waited long enough" do
    users(:jason).email_notifications.create!(room: rooms(:designers), message: messages(:third), created_at: 16.minutes.ago)
    users(:jason).email_notifications.create!(room: rooms(:watercooler), message: messages(:fourth), created_at: 1.minute.ago)
    users(:jz).email_notifications.create!(room: rooms(:designers), message: messages(:second), created_at: 1.minute.ago)

    assert_enqueued_with job: EmailNotification::DeliverJob, args: [ users(:jason) ], queue: "email" do
      EmailNotification.deliver_all
    end
    assert_enqueued_jobs 1, only: EmailNotification::DeliverJob
  end
end
