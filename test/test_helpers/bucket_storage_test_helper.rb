module BucketStorageTestHelper
  # Signing a bucket's URL is done locally, so a bucket that doesn't exist does for serving files already processed
  def with_files_in_a_bucket
    previous = ActiveStorage::Blob.services
    ActiveStorage::Blob.services = ActiveStorage::Service::Registry.new \
      test: { service: "S3", bucket: "campfire", region: "us-east-1", access_key_id: "key", secret_access_key: "secret" }
    yield
  ensure
    ActiveStorage::Blob.services = previous
  end
end
