require "test_helper"

class Accounts::ImportsControllerTest < ActionDispatch::IntegrationTest
  setup do
    sign_in :david
  end

  test "create starts the import and shows its progress" do
    assert_enqueued_with job: ImportJob do
      post account_imports_url, params: { import: { export: fixture_file_upload("discord_export.zip", "application/zip") } }
    end

    import = Import.last
    assert_equal users(:david), import.creator
    assert_redirected_to account_import_url(import)

    get account_import_url(import)
    assert_response :success
    assert_includes response.body, "Reading the export"
  end

  test "only one import runs at a time" do
    imports(:discord).update!(status: :processing)

    get new_account_import_url
    assert_redirected_to account_import_url(imports(:discord))

    assert_no_difference -> { Import.count } do
      post account_imports_url, params: { import: { export: fixture_file_upload("discord_export.zip", "application/zip") } }
    end
    assert_redirected_to account_import_url(imports(:discord))
  end

  test "show goes to the first room once the import is done" do
    get account_import_url(imports(:discord))
    assert_redirected_to room_url(Room.original)
  end

  test "a failed import explains why and can be tried again" do
    imports(:discord).update!(status: :failed, failure: "unreadable")

    get account_import_url(imports(:discord))
    assert_includes response.body, "This isn&#39;t a Slack or Discord export"

    assert_enqueued_with job: ImportJob, args: [ imports(:discord) ] do
      post account_import_retry_url(imports(:discord))
    end
    assert_redirected_to account_import_url(imports(:discord))
    assert imports(:discord).reload.pending?
  end

  test "only administrators can import" do
    sign_in :jz

    get new_account_import_url
    assert_response :forbidden

    post account_imports_url, params: { import: { export: fixture_file_upload("discord_export.zip", "application/zip") } }
    assert_response :forbidden

    post account_import_retry_url(imports(:discord))
    assert_response :forbidden
  end
end
