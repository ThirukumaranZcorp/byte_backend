class ApplicationController < ActionController::API
  before_action :configure_permitted_parameters, if: :devise_controller?
  respond_to :json
  before_action :authorize_request
  before_action :set_default_format

  private

  def set_default_format
    request.format = :json
  end

  def authorize_request
    scheme, token = request.headers['Authorization'].to_s.split(' ', 2)

    unless scheme&.casecmp?('Bearer') && token.present?
      return render json: { error: 'Missing token' },
                    status: :unauthorized
    end

    begin
      @current_user = Warden::JWTAuth::UserDecoder.new.call(
        token,
        :user,
        nil
      )
    rescue JWT::DecodeError, ActiveRecord::RecordNotFound
      render json: { error: 'Invalid token' },
             status: :unauthorized
    end
  end

  protected

  def configure_permitted_parameters
    devise_parameter_sanitizer.permit(:sign_up, keys: [:name])
    devise_parameter_sanitizer.permit(:account_update, keys: [:name])
  end
end
