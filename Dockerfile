FROM ruby:3.3.11

# Install jemalloc
RUN apt-get update -qq && apt-get install -y --no-install-recommends libjemalloc2 && ldconfig && rm -rf /var/lib/apt/lists/*
WORKDIR /usr/src/app
COPY Gemfile* /usr/src/app/
RUN bundle install
COPY . /usr/src/app/
# Set ENV vars to use jemalloc AFTER build steps
ENV LD_PRELOAD=libjemalloc.so.2
ENV MALLOC_CONF=background_thread:true,dirty_decay_ms:1000,muzzy_decay_ms:1000

# Configure an entry point, so we don't need to specify
# "bundle exec" for each of our commands.
ENTRYPOINT ["bundle", "exec"]
