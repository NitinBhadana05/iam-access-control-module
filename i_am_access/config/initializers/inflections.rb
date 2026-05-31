# Add new inflection rules using the following format. Inflections
# are locale specific, and you may define rules for as many different
# locales as you wish.

ActiveSupport::Inflector.inflections(:en) do |inflect|
  # Ensure the Iam namespace is treated as an acronym so that autoloading
  # maps `iam` directories/files to the `Iam` constant (not `IAM` or `Iam`
  # being misread). e.g. lib/iam/token_issuer.rb => Iam::TokenIssuer.
  inflect.acronym "Iam"
end
