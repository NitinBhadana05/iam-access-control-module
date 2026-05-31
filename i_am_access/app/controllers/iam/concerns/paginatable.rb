# frozen_string_literal: true

module Iam
  module Concerns
    # Offset pagination helper shared by index/CSV actions.
    #
    # Convention:
    #   - `page`     query param, 1-indexed (default 1)
    #   - `per_page` query param, default 25, hard-capped at 100, floored at 1
    #
    # `paginate(scope)` returns `[records, meta]` where meta is
    #   { total_count:, total_pages:, current_page: }.
    module Paginatable
      extend ActiveSupport::Concern

      DEFAULT_PER_PAGE = 25
      MAX_PER_PAGE = 100

      # @param scope [ActiveRecord::Relation]
      # @return [Array(ActiveRecord::Relation, Hash)]
      def paginate(scope)
        page = current_page
        per  = current_per_page

        total_count = scope.except(:order, :limit, :offset).count
        total_count = total_count.values.sum if total_count.is_a?(Hash) # grouped scopes
        total_pages = total_count.zero? ? 0 : (total_count.to_f / per).ceil

        records = scope.limit(per).offset((page - 1) * per)

        meta = {
          total_count: total_count,
          total_pages: total_pages,
          current_page: page
        }

        [records, meta]
      end

      def current_page
        value = params[:page].to_i
        value < 1 ? 1 : value
      end

      def current_per_page
        value = params[:per_page].present? ? params[:per_page].to_i : DEFAULT_PER_PAGE
        value = DEFAULT_PER_PAGE if value <= 0
        [value, MAX_PER_PAGE].min
      end
    end
  end
end
