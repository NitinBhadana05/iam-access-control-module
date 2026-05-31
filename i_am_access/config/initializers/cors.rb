# Cross-Origin Resource Sharing (CORS).
# Permissive configuration suitable for a demo / development SPA client.
# Tighten `origins` for production deployments.

Rails.application.config.middleware.insert_before 0, Rack::Cors do
  allow do
    origins "*"

    resource "*",
      headers: :any,
      methods: %i[get post put patch delete options head],
      expose: %w[Authorization],
      max_age: 600
  end
end
