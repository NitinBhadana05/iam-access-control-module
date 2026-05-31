# Warm the in-memory RBAC permission grid at boot.
#
# Iam::PermissionChecker memoizes the full (role -> resource/action/scope) grid
# at the class level so that authorization checks never hit the database on the
# request path. We rebuild it inside `to_prepare` so it is reloaded on every code
# reload in development.
#
# The whole thing is wrapped in begin/rescue because at certain boot phases
# (e.g. `db:create`, `db:migrate`, asset precompile, or a fresh container before
# migrations have run) the database/tables may not exist yet. A missing database
# must NOT crash application boot.

Rails.application.config.to_prepare do
  begin
    Iam::PermissionChecker.reload!
  rescue ActiveRecord::NoDatabaseError,
         ActiveRecord::StatementInvalid,
         ActiveRecord::ConnectionNotEstablished,
         PG::ConnectionBad => e
    Rails.logger.warn("[permission_grid] Skipping PermissionChecker warm-up: #{e.class}: #{e.message}")
  rescue NameError => e
    # Iam::PermissionChecker not loaded yet (e.g. during early rake tasks).
    Rails.logger.warn("[permission_grid] PermissionChecker unavailable at boot: #{e.message}")
  end
end
