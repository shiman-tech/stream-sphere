from fastapi import APIRouter, Cookie, HTTPException, Response
import boto3
from fastapi.params import Depends
from sqlalchemy.orm import Session

from db import db
from db.db import get_db
from db.models.user import User
from helper.auth_helper import get_secret_hash
from middleware.user_middleware import get_current_user
from pydantic_models.auth_models import (
    ConfirmSignupRequest,
    LoginRequest,
    SignupRequest,
)
from secret_keys import SecretKeys


router = APIRouter()
secret_keys = SecretKeys()

COGNITO_CLIENT_ID = secret_keys.COGNITO_CLIENT_ID
COGNITO_CLIENT_SECRET = secret_keys.COGNITO_CLIENT_SECRET

cognito_client = boto3.client("cognito-idp", region_name=secret_keys.REGION_NAME)


@router.post("/signup")
def signup_user(data: SignupRequest, Session=Depends(get_db)):

    try:
        secret_hash = get_secret_hash(
            data.email,
            COGNITO_CLIENT_ID,
            COGNITO_CLIENT_SECRET,
        )
        cognito_response = cognito_client.sign_up(
            ClientId=COGNITO_CLIENT_ID,
            Username=data.email,
            Password=data.password,
            SecretHash=secret_hash,
            UserAttributes=[
                {"Name": "email", "Value": data.email},
                {"Name": "name", "Value": data.name},
            ],
        )
        cognito_sub = cognito_response.get("UserSub")
        if not cognito_sub:
            raise HTTPException(400, "Cognito did not return a valid User Sub")

        new_user = User(name=data.name, email=data.email, cognito_sub=cognito_sub)
        Session.add(new_user)
        Session.commit()
        Session.refresh(new_user)

        return {"msg": "Signup successful. Please verify your email."}
    except Exception as e:
        raise HTTPException(400, f"Cognito signup exception : {e}")


@router.post("/login")
def login_user(data: LoginRequest, response: Response):

    try:
        secret_hash = get_secret_hash(
            data.email,
            COGNITO_CLIENT_ID,
            COGNITO_CLIENT_SECRET,
        )
        cognito_response = cognito_client.initiate_auth(
            ClientId=COGNITO_CLIENT_ID,
            AuthFlow="USER_PASSWORD_AUTH",
            AuthParameters={
                "USERNAME": data.email,
                "PASSWORD": data.password,
                "SECRET_HASH": secret_hash,
            },
        )

        auth_result = cognito_response.get("AuthenticationResult")

        if not auth_result:
            raise HTTPException(400, "Incorrect cognito response")
        access_token = auth_result.get("AccessToken")
        refresh_token = auth_result.get("RefreshToken")

        response.set_cookie(
            key="access_token", value=access_token, httponly=True, secure=True
        )

        response.set_cookie(
            key="refresh_token", value=refresh_token, httponly=True, secure=True
        )

        return {"message": "user successfully logged in"}
    except Exception as e:
        raise HTTPException(400, f"Cognito login exception : {e}")


@router.post("/confirm-signup")
def confirm_user(data: ConfirmSignupRequest):

    try:
        secret_hash = get_secret_hash(
            data.email,
            COGNITO_CLIENT_ID,
            COGNITO_CLIENT_SECRET,
        )
        cognito_response = cognito_client.confirm_sign_up(
            ClientId=COGNITO_CLIENT_ID,
            Username=data.email,
            ConfirmationCode=data.otp,
            SecretHash=secret_hash,
        )

        return {"message": "User confirmed succussfully"}
    except Exception as e:
        raise HTTPException(400, f"Cognito signup exception : {e}")


@router.post("/refresh")
def refresh_token(
    refresh_token: str = Cookie(None),
    user_cognito_sub: str = Cookie(None),
    response: Response = None,
):

    if not refresh_token or not user_cognito_sub:
        raise HTTPException(401, "No active session to refresh")

    try:
        secret_hash = get_secret_hash(
            user_cognito_sub,
            COGNITO_CLIENT_ID,
            COGNITO_CLIENT_SECRET,
        )
        cognito_response = cognito_client.initiate_auth(
            ClientId=COGNITO_CLIENT_ID,
            AuthFlow="REFRESH_TOKEN_AUTH",
            AuthParameters={
                "REFRESH_TOKEN": refresh_token,
                "SECRET_HASH": secret_hash,
            },
        )

        auth_result = cognito_response.get("AuthenticationResult")

        if not auth_result:
            raise HTTPException(400, "Incorrect cognito response")
        access_token = auth_result.get("AccessToken")

        response.set_cookie(
            key="access_token", value=access_token, httponly=True, secure=True
        )

        return {"message": "access token refreshed"}
    except Exception as e:
        raise HTTPException(400, f"Cognito signup exception : {e}")


@router.get("/me")
def get_my_profile(user=Depends(get_current_user)):
    return {"message": "You are authenticated", "user": user}
