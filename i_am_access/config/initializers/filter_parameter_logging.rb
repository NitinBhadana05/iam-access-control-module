# Configure parameters to be partially matched (e.g. passw matches password) and filtered from the log file.
# Use this to limit dumping of sensitive credentials/secrets to logs.

Rails.application.config.filter_parameters += [
  :passw, :password, :password_digest, :password_confirmation,
  :token, :refresh_token, :access_token, :token_digest,
  :secret, :authorization, :jwt
]
