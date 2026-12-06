require "test_helper"

class Accounts::Imports::RetriesControllerTest < ActionDispatch::IntegrationTest
  setup do
    sign_in :david
    imports(:discord).update!(status: :failed, failure: "crashed")
  end

  test "create runs a stopped import again" do
    assert_enqueued_with job: ImportJob, args: [ imports(:discord) ] do
      post account_import_retry_url(imports(:discord))
    end

    assert_redirected_to account_import_url(imports(:discord))
    assert imports(:discord).reload.pending?
  end

  test "create waits for a running import, including this one tried twice" do
    post account_import_retry_url(imports(:discord))

    assert_no_enqueued_jobs only: ImportJob do
      post account_import_retry_url(imports(:discord))
    end
    assert_redirected_to account_import_url(imports(:discord))
  end

  test "only administrators can try again" do
    sign_in :jz

    post account_import_retry_url(imports(:discord))
    assert_response :forbidden
  end
end
