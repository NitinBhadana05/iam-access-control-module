# frozen_string_literal: true

module Iam
  # Tenant administration. Tenants are a global resource (the Tenant model is not
  # tenant-default-scoped), so these endpoints are gated on the `tenant:*`
  # permissions which only platform_admin holds (scope any_tenant).
  class TenantsController < BaseController
    # GET /api/v1/tenants
    def index
      authorize!("tenant", "read")

      tenants = Iam::Tenant.order(:name)
      records, meta = paginate(tenants)

      render json: { data: records.map { |t| serialize_tenant(t) }, meta: meta }, status: :ok
    end

    # GET /api/v1/tenants/:id
    def show
      authorize!("tenant", "read")

      render json: serialize_tenant(Iam::Tenant.find(params[:id])), status: :ok
    end

    # POST /api/v1/tenants
    def create
      authorize!("tenant", "create")

      tenant = Iam::Tenant.create!(create_params)

      audit!("tenant.created", tenant_id: tenant.id, slug: tenant.slug)
      render json: serialize_tenant(tenant), status: :created
    end

    # PATCH /api/v1/tenants/:id
    def update
      authorize!("tenant", "update")

      tenant = Iam::Tenant.find(params[:id])
      tenant.update!(update_params)

      audit!("tenant.updated", tenant_id: tenant.id, slug: tenant.slug)
      render json: serialize_tenant(tenant), status: :ok
    end

    private

    def create_params
      params.permit(:name, :slug, :status, :timezone).tap do |p|
        p.require(:name)
        p.require(:slug)
      end
    end

    def update_params
      params.permit(:name, :status, :timezone)
    end

    def serialize_tenant(tenant)
      {
        id: tenant.id,
        name: tenant.name,
        slug: tenant.slug,
        status: tenant.status,
        timezone: tenant.timezone,
        created_at: tenant.created_at&.iso8601
      }
    end
  end
end
