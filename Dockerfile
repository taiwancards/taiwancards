# syntax=docker/dockerfile:1

ARG RUBY_VERSION=4.0.10
FROM docker.io/library/ruby:${RUBY_VERSION}-slim AS base

WORKDIR /rails

RUN apt-get update -qq && \
    apt-get install --no-install-recommends -y libjemalloc2 && \
    ln -s "/usr/lib/$(uname -m)-linux-gnu/libjemalloc.so.2" /usr/local/lib/libjemalloc.so && \
    rm -rf /var/lib/apt/lists /var/cache/apt/archives

ENV RAILS_ENV=production \
    BUNDLE_DEPLOYMENT=1 \
    BUNDLE_PATH=/usr/local/bundle \
    BUNDLE_WITHOUT=development:test

FROM base AS build

RUN apt-get update -qq && \
    apt-get install --no-install-recommends -y build-essential git libyaml-dev pkg-config && \
    rm -rf /var/lib/apt/lists /var/cache/apt/archives

COPY .ruby-version Gemfile Gemfile.lock ./
RUN bundle install --jobs 2 && \
    rm -rf ~/.bundle "${BUNDLE_PATH}"/ruby/*/cache "${BUNDLE_PATH}"/ruby/*/bundler/gems/*/.git && \
    bundle exec bootsnap precompile -j 1 --gemfile

COPY . .

ARG RELEASE
RUN mkdir -p app/assets/builds log tmp/pids storage data media && \
    printf '%s\n' "${RELEASE:?}" > REVISION

RUN --mount=type=secret,id=R2_ENDPOINT,env=R2_ENDPOINT \
    --mount=type=secret,id=R2_ACCESS_KEY_ID,env=R2_ACCESS_KEY_ID \
    --mount=type=secret,id=R2_SECRET_ACCESS_KEY,env=R2_SECRET_ACCESS_KEY \
    --mount=type=secret,id=R2_RUNTIME_BUCKET,env=R2_RUNTIME_BUCKET \
    test -n "$R2_ENDPOINT" && \
    SECRET_KEY_BASE_DUMMY=1 bundle exec rails deploy:hydrate && \
    find data media -exec touch -h -d @0 {} +

ARG ASSETS_BASE_URL
ARG MEDIA_BASE_URL
RUN bundle exec bootsnap precompile -j 1 app/ lib/ && \
    SECRET_KEY_BASE_DUMMY=1 bundle exec rails assets:precompile && \
    mkdir /payload && mv data media /payload/

FROM base

RUN groupadd --system --gid 1000 rails && \
    useradd rails --uid 1000 --gid 1000 --create-home --shell /bin/bash

COPY --from=build --link "${BUNDLE_PATH}" "${BUNDLE_PATH}"
COPY --from=build --link --chown=1000:1000 /payload/data /rails/data
COPY --from=build --link --chown=1000:1000 /payload/media /rails/media
COPY --from=build --link --chown=1000:1000 /rails /rails

ENV LD_PRELOAD=/usr/local/lib/libjemalloc.so \
    PORT=3000

USER 1000:1000
EXPOSE 3000
CMD ["bundle", "exec", "puma", "-C", "config/puma.rb"]
