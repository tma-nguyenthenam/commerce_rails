ARG RUBY_VERSION=3.4.5

FROM docker.io/library/ruby:$RUBY_VERSION-slim

WORKDIR /inventory

RUN apt-get update -qq && \
    apt-get install --no-install-recommends -y \
    build-essential \
    && rm -rf /var/lib/apt/lists/*

RUN gem install foreman

COPY Gemfile Gemfile.lock ./

RUN bundle config set version system

RUN bundle config set frozen false

RUN bundle install

COPY . .

EXPOSE 9393

# CMD ["bundle", "exec", "puma", "-b", "tcp://0.0.0.0:9393"]
CMD ["foreman", "start"]
