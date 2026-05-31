class CreateRoles < ActiveRecord::Migration[7.1]
  def change
    create_table :roles do |t|
      t.string :name, limit: 50, null: false
      t.text :description

      t.timestamps
    end

    add_index :roles, :name, unique: true
  end
end
