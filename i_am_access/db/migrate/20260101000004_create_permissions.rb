class CreatePermissions < ActiveRecord::Migration[7.1]
  def change
    create_table :permissions do |t|
      t.string :resource, limit: 50, null: false
      t.string :action, limit: 50, null: false
      t.string :scope, limit: 20, null: false
      t.text :description

      t.timestamps
    end

    add_index :permissions, %i[resource action scope], unique: true,
      name: "index_permissions_on_resource_action_scope"

    add_check_constraint :permissions,
      "scope IN ('same_tenant', 'any_tenant')",
      name: "permissions_scope_check"
  end
end
