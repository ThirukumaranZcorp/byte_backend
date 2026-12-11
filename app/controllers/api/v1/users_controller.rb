require "uri"

class Api::V1::UsersController < ApplicationController
  skip_before_action :authorize_request, only: [:destroy, :forgot_password, :change_password, :reset_password]

  rate_limit to: 5,
             within: 15.minutes,
             only: :forgot_password,
             name: "forgot-password",
             with: -> {
               render json: {
                 error: "Too many requests. Please try again later."
               }, status: :too_many_requests
             }

  rate_limit to: 10,
             within: 15.minutes,
             only: :reset_password,
             name: "reset-password",
             with: -> {
               render json: {
                 error: "Too many requests. Please try again later."
               }, status: :too_many_requests
             }

  def forgot_password
    email = params[:email].to_s.strip.downcase

    if email.blank? ||
       email.length > 254 ||
       !email.match?(URI::MailTo::EMAIL_REGEXP)
      return render json: {
        error: "Please enter a valid email address"
      }, status: :unprocessable_entity
    end

    user = User.find_for_database_authentication(email: email)

    if user
      begin
        user.send_reset_password_instructions
      rescue StandardError => error
        Rails.logger.error(
          "Password reset delivery failed: #{error.class.name}"
        )
      end
    end

    render json: {
      message: "If an account exists with this email address, password reset instructions will be sent."
    }, status: :ok
  end

  def reset_password
    token = params[:reset_password_token]
    password = params[:password]
    confirmation = params[:password_confirmation]

    unless token.is_a?(String) &&
           token.present? &&
           token.bytesize <= 256
      return render json: {
        error: "Invalid or expired password reset link"
      }, status: :unprocessable_entity
    end

    unless password.is_a?(String) &&
           confirmation.is_a?(String) &&
           password.present? &&
           confirmation.present?
      return render json: {
        error: "Password and password confirmation are required"
      }, status: :unprocessable_entity
    end

    unless password == confirmation
      return render json: {
        error: "Password confirmation doesn't match"
      }, status: :unprocessable_entity
    end

    unless Devise.password_length.cover?(password.length) &&
           password.bytesize <= 72
      return render json: {
        error: "Password must meet the configured length requirements and must not exceed 72 bytes"
      }, status: :unprocessable_entity
    end

    token_digest = Devise.token_generator.digest(
      User,
      :reset_password_token,
      token
    )

    reset_successful = User.transaction do
      user = User.lock.find_by(
        reset_password_token: token_digest
      )

      if user &&
         user.reset_password_period_valid?
        user.reset_password(password, confirmation)
      else
        false
      end
    end

    if reset_successful
      render json: {
        message: "Password reset successfully. Please log in with your new password."
      }, status: :ok
    else
      render json: {
        error: "Invalid or expired password reset link"
      }, status: :unprocessable_entity
    end
  end


  def change_password
    user = User.find_by(id: params[:user_id])

    return render json: { error: "User not found" }, status: :not_found unless user

    unless user.valid_password?(params[:current_password])
      return render json: { error: "Current password is incorrect" }, status: :unprocessable_entity
    end

    if params[:password].blank? || params[:password_confirmation].blank?
      return render json: { error: "Password and password confirmation are required" }, status: :unprocessable_entity
    end

    unless params[:password] == params[:password_confirmation]
      return render json: { error: "Password confirmation doesn't match" }, status: :unprocessable_entity
    end

    if user.update(password: params[:password], password_confirmation: params[:password_confirmation])
      render json: { message: "Password changed successfully" }, status: :ok
    else
      render json: { error: user.errors.full_messages }, status: :unprocessable_entity
    end
  end

  def destroy
    user = User.find_by(id: params[:id])

    return render json: { error: "User not found" }, status: :not_found unless user

    if user.destroy
      render json: { message: "User deleted successfully" }, status: :ok
    else
      render json: { error: user.errors.full_messages }, status: :unprocessable_entity
    end
  end
end
