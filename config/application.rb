# frozen_string_literal: true

require_relative 'boot'

# 使っている機能だけを読み込む。rails/all は Action Cable・Active Storage・Action Mailbox など、
# このAPIで使っていない機能の公開ルートまで追加してしまう。
require 'rails'
require 'active_model/railtie'
require 'active_record/railtie'
require 'action_controller/railtie'
require 'action_view/railtie'

# Require the gems listed in Gemfile, including any gems
# you've limited to :test, :development, or :production.
Bundler.require(*Rails.groups)

module App
  class Application < Rails::Application
    # Keep the existing application defaults while upgrading the framework.
    # New Rails defaults can be adopted separately after compatibility review.
    config.load_defaults 7.0

    # lib配下もオートロード対象にする
    config.autoload_paths += %W[#{config.root}/lib]
    # Configuration for the application, engines, and railties goes here.
    #
    # These settings can be overridden in specific environments using the files
    # in config/environments, which are processed later.
    #
    # config.time_zone = "Central Time (US & Canada)"

    # 検証エラーなど利用者に返す文言は日本語（config/locales/ja.yml）
    config.i18n.default_locale = :ja
    # config.eager_load_paths << Rails.root.join("extras")

    # Only loads a smaller set of middleware suitable for API only apps.
    # Middleware like session, flash, cookies can be added back manually.
    # Skip views, helpers and assets when generating a new resource.
    config.api_only = true

    # X-Runtime（処理時間）ヘッダーを返さない。フロントは使っておらず、処理時間の差から
    # 内部の分岐（該当データの有無など）を推測する手がかりになるため。
    config.middleware.delete Rack::Runtime

    config.generators do |g|
      g.test_framework :rspec
    end
  end
end
