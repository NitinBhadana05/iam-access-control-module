# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[7.1].define(version: 2026_01_01_000011) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "citext"
  enable_extension "plpgsql"

  create_table "audit_logs", force: :cascade do |t|
    t.bigint "tenant_id", null: false
    t.bigint "user_id"
    t.string "event_type", limit: 60, null: false
    t.inet "ip_address"
    t.string "user_agent", limit: 255
    t.jsonb "metadata", default: {}, null: false
    t.datetime "occurred_at", null: false
    t.index ["metadata"], name: "index_audit_logs_on_metadata", using: :gin
    t.index ["tenant_id", "event_type"], name: "index_audit_logs_on_tenant_id_and_event_type"
    t.index ["user_id", "occurred_at"], name: "index_audit_logs_on_user_id_and_occurred_at"
  end

  create_table "notifications", force: :cascade do |t|
    t.bigint "tenant_id", null: false
    t.bigint "user_id", null: false
    t.string "kind", limit: 60, null: false
    t.string "title", limit: 255
    t.text "body"
    t.datetime "read_at"
    t.datetime "created_at", null: false
    t.index ["tenant_id"], name: "index_notifications_on_tenant_id"
    t.index ["user_id", "read_at"], name: "index_notifications_on_user_id_and_read_at"
    t.index ["user_id"], name: "index_notifications_on_user_id"
  end

  create_table "password_reset_tokens", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "token_digest", null: false
    t.datetime "expires_at", null: false
    t.datetime "used_at"
    t.datetime "created_at", null: false
    t.index ["token_digest"], name: "index_password_reset_tokens_on_token_digest"
    t.index ["user_id"], name: "index_password_reset_tokens_on_user_id"
  end

  create_table "permissions", force: :cascade do |t|
    t.string "resource", limit: 50, null: false
    t.string "action", limit: 50, null: false
    t.string "scope", limit: 20, null: false
    t.text "description"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["resource", "action", "scope"], name: "index_permissions_on_resource_action_scope", unique: true
    t.check_constraint "scope::text = ANY (ARRAY['same_tenant'::character varying, 'any_tenant'::character varying]::text[])", name: "permissions_scope_check"
  end

  create_table "refresh_tokens", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "jti", null: false
    t.string "token_digest", null: false
    t.datetime "expires_at", null: false
    t.datetime "revoked_at"
    t.datetime "created_at", null: false
    t.index ["jti"], name: "index_refresh_tokens_on_jti", unique: true
    t.index ["token_digest"], name: "index_refresh_tokens_on_token_digest"
    t.index ["user_id"], name: "index_refresh_tokens_on_user_id"
  end

  create_table "role_permissions", force: :cascade do |t|
    t.bigint "role_id", null: false
    t.bigint "permission_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["permission_id"], name: "index_role_permissions_on_permission_id"
    t.index ["role_id", "permission_id"], name: "index_role_permissions_on_role_id_and_permission_id", unique: true
    t.index ["role_id"], name: "index_role_permissions_on_role_id"
  end

  create_table "roles", force: :cascade do |t|
    t.string "name", limit: 50, null: false
    t.text "description"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["name"], name: "index_roles_on_name", unique: true
  end

  create_table "tenants", force: :cascade do |t|
    t.string "name", limit: 255, null: false
    t.string "slug", limit: 60, null: false
    t.string "status", limit: 20, default: "active", null: false
    t.string "timezone", limit: 60, default: "Asia/Kolkata", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["slug"], name: "index_tenants_on_slug", unique: true
    t.check_constraint "status::text = ANY (ARRAY['active'::character varying, 'suspended'::character varying, 'archived'::character varying]::text[])", name: "tenants_status_check"
  end

  create_table "user_roles", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.bigint "role_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["role_id"], name: "index_user_roles_on_role_id"
    t.index ["user_id", "role_id"], name: "index_user_roles_on_user_id_and_role_id", unique: true
    t.index ["user_id"], name: "index_user_roles_on_user_id"
  end

  create_table "users", force: :cascade do |t|
    t.bigint "tenant_id", null: false
    t.citext "email", null: false
    t.string "password_digest", limit: 60
    t.string "full_name", limit: 255
    t.string "status", limit: 20, default: "invited", null: false
    t.integer "failed_login_attempts", default: 0, null: false
    t.datetime "last_login_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["tenant_id", "email"], name: "index_users_on_tenant_id_and_email", unique: true
    t.index ["tenant_id"], name: "index_users_on_tenant_id"
    t.check_constraint "failed_login_attempts >= 0", name: "users_failed_login_attempts_check"
    t.check_constraint "status::text = ANY (ARRAY['active'::character varying, 'invited'::character varying, 'deactivated'::character varying, 'locked'::character varying]::text[])", name: "users_status_check"
  end

  add_foreign_key "audit_logs", "tenants"
  add_foreign_key "audit_logs", "users"
  add_foreign_key "notifications", "tenants"
  add_foreign_key "notifications", "users"
  add_foreign_key "password_reset_tokens", "users"
  add_foreign_key "refresh_tokens", "users"
  add_foreign_key "role_permissions", "permissions"
  add_foreign_key "role_permissions", "roles"
  add_foreign_key "user_roles", "roles"
  add_foreign_key "user_roles", "users"
  add_foreign_key "users", "tenants"
end
