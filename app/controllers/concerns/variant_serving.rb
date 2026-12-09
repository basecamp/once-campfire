module VariantServing
  private

  def stored_in_bucket?(variant)
    !variant.service.respond_to?(:path_for)
  end

  def send_variant(variant, content_type:)
    send_file variant.service.path_for(variant.key), content_type: content_type, disposition: :inline
  end

  # Answered without an ETag, so a 304 never renews a redirect whose signed URL has expired. A browser and Thruster
  # can each keep it for max_age, so twice max_age has to stay under service_urls_expire_in.
  def redirect_to_variant(variant, max_age:)
    expires_in max_age, public: true
    redirect_to variant.url, allow_other_host: true
  end
end
