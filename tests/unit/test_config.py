from app.config import Config


def test_pool_pre_ping_enabled():
    # Regression: without pre-ping, connections killed by a DB restart
    # surface as 500s (docs/evidence/ex07/03-postman.md).
    assert Config.SQLALCHEMY_ENGINE_OPTIONS["pool_pre_ping"] is True
