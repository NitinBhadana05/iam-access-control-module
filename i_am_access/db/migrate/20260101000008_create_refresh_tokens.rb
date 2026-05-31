class CreateRefreshTokens < ActiveRecord::Migration[7.1]
  def change
    create_table :refresh_tokens do |t|
      t.references :user, null: false, foreign_key: true
      t.string :jti, null: false
      t.string :token_digest, null: false
      t.datetime :expires_at, null: false
      t.datetime :revoked_at

      t.datetime :created_at, null: false
    end

    add_index :refresh_tokens, :jti, unique: true
    add_index :refresh_tokens, :token_digest
  end
end
