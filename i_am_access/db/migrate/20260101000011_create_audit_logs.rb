class CreateAuditLogs < ActiveRecord::Migration[7.1]
  def change
    create_table :audit_logs do |t|
      t.bigint :tenant_id, null: false
      t.bigint :user_id
      t.string :event_type, limit: 60, null: false
      t.inet :ip_address
      t.string :user_agent, limit: 255
      t.jsonb :metadata, null: false, default: {}
      t.datetime :occurred_at, null: false
    end

    add_index :audit_logs, %i[user_id occurred_at]
    add_index :audit_logs, %i[tenant_id event_type]
    add_index :audit_logs, :metadata, using: :gin

    add_foreign_key :audit_logs, :tenants, column: :tenant_id
    add_foreign_key :audit_logs, :users, column: :user_id
  end
end
