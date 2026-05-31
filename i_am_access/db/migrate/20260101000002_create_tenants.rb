class CreateTenants < ActiveRecord::Migration[7.1]
  def change
    create_table :tenants do |t|
      t.string :name, limit: 255, null: false
      t.string :slug, limit: 60, null: false
      t.string :status, limit: 20, null: false, default: "active"
      t.string :timezone, limit: 60, null: false, default: "Asia/Kolkata"

      t.timestamps
    end

    add_index :tenants, :slug, unique: true

    add_check_constraint :tenants,
      "status IN ('active', 'suspended', 'archived')",
      name: "tenants_status_check"
  end
end
