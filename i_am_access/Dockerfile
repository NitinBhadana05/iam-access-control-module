# syntax=docker/dockerfile:1
FROM ruby:3.4.5-slim

ENV RAILS_ENV=production \
    BUNDLE_DEPLOYMENT=1 \
    BUNDLE_WITHOUT="development:test" \
    LANG=C.UTF-8

# System dependencies: postgres client libs + build tools for native gems.
RUN apt-get update -qq && \
    apt-get install --no-install-recommends -y \
      build-essential \
      libpq-dev \
      git \
      curl && \
    rm -rf /var/lib/apt/lists/*

WORKDIR /app

# Install gems first to leverage Docker layer caching.
COPY Gemfile Gemfile.lock* ./
RUN gem install bundler && \
    bundle install --jobs 4 --retry 3

# Copy the application.
COPY . .

# Precompile bootsnap cache (best effort).
RUN bundle exec bootsnap precompile --gemfile app/ lib/ || true

EXPOSE 3000

CMD ["bundle", "exec", "puma", "-C", "config/puma.rb"]
