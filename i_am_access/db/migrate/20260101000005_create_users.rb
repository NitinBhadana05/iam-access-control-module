class CreateUsers < ActiveRecord::Migration[7.1]
  def change
    create_table :users do |t|
      t.bigint :tenant_id, null: false
      t.citext :email, null: false
      t.string :password_digest, limit: 60
      t.string :full_name, limit: 255
      t.string :status, limit: 20, null: false, default: "invited"
      t.integer :failed_login_attempts, null: false, default: 0
      t.datetime :last_login_at

      t.timestamps
    end

    add_index :users, :tenant_id
    add_index :users, %i[tenant_id email], unique: true

    add_foreign_key :users, :tenants, column: :tenant_id

    add_check_constraint :users,
      "status IN ('active', 'invited', 'deactivated', 'locked')",
      name: "users_status_check"

    add_check_constraint :users,
      "failed_login_attempts >= 0",
      name: "users_failed_login_attempts_check"
  end
end
