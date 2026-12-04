class CreateImports < ActiveRecord::Migration[8.2]
  def change
    create_table :imports do |t|
      t.references :creator, null: false, foreign_key: { to_table: :users }
      t.string :source
      t.integer :status, default: 0, null: false
      t.integer :rooms_total, default: 0, null: false
      t.integer :rooms_imported, default: 0, null: false
      t.string :failure

      t.timestamps
    end

    create_table :import_origins do |t|
      t.string :key, null: false, index: { unique: true }
      t.references :record, polymorphic: true, null: false

      t.timestamps
    end
  end
end
