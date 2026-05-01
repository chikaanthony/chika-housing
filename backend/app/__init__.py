from flask import Flask
from .extensions import db, migrate

def create_app():
    app = Flask(__name__)

    # Temporary configuration for testing
    app.config['SECRET_KEY'] = 'dev-secret-key-change-in-production'
    app.config['SQLALCHEMY_DATABASE_URI'] = 'sqlite:///celebrity.db'
    app.config['SQLALCHEMY_TRACK_MODIFICATIONS'] = False

    # Initialize Extensions
    db.init_app(app)
    migrate.init_app(app, db)

    # Register Blueprints
    from .routes.auth_routes import auth_bp
    app.register_blueprint(auth_bp)

    # Import models so the database knows they exist
    with app.app_context():
        from .models.user import User
        from .models.listing import Listing

    @app.route('/')
    def index():
        return {"message": "Celebrity Housing API is Live!"}

    return app