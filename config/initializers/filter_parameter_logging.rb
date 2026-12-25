# Be sure to restart your server when you modify this file.

# Configure parameters to be filtered from the log file. Use this to limit dissemination of
# sensitive information. See the ActiveSupport::ParameterFilter documentation for supported
# notations and behaviors.
Rails.application.config.filter_parameters += %i[
  passw secret token _key crypt salt certificate otp ssn
]
# レビュー本文。部分一致にすると、content_difficulty（難易度）や content_quality（充実度）まで隠れる
Rails.application.config.filter_parameters << /\Acontent\z/
