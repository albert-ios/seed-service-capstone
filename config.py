from psycopg.conninfo import make_conninfo
from pydantic import SecretStr
from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    model_config = SettingsConfigDict(env_file=".env", env_file_encoding="utf-8", extra="ignore")

    app_env: str = "dev"
    greeting: str = "Привет из seed-service!"
    database_url: str = "postgresql://appuser@localhost:5432/appdb"
    database_password: SecretStr | None = None

    @property
    def database_conninfo(self) -> str:
        if self.database_password is None:
            return self.database_url
        return make_conninfo(
            self.database_url, password=self.database_password.get_secret_value()
        )


settings = Settings()
