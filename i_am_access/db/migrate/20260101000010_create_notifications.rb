class CreateNotifications < ActiveRecord::Migration[7.1]
  def change
    create_table :notifications do |t|
      t.references :tenant, null: false, foreign_key: true
      t.references :user, null: false, foreign_key: true
      t.string :kind, limit: 60, null: false
      t.string :title, limit: 255
      t.text :body
      t.datetime :read_at

      t.datetime :created_at, null: false
    end

    add_index :notifications, %i[user_id read_at]
  end
end
