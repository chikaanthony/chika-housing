from flask import Blueprint, request, jsonify
from ..models.user import User
from ..extensions import db

auth_bp = Blueprint('auth', __name__, url_prefix='/auth')

@auth_bp.route('/register', methods=['POST'])
def register():
    """
    Register a new user
    Expected JSON payload: {
        "email": "user@example.com",
        "full_name": "John Doe",
        "firebase_uid": "firebase_user_id",
        "role": "tenant" or "landlord"
    }
    """
    try:
        # Get JSON data from request
        data = request.get_json()

        # Validate required fields
        required_fields = ['email', 'full_name', 'firebase_uid', 'role']
        for field in required_fields:
            if field not in data:
                return jsonify({'error': f'Missing required field: {field}'}), 400

        email = data['email']
        full_name = data['full_name']
        firebase_uid = data['firebase_uid']
        role = data['role']

        # Validate role
        if role not in ['tenant', 'landlord']:
            return jsonify({'error': 'Role must be either "tenant" or "landlord"'}), 400

        # Check if user already exists (by firebase_uid)
        existing_user = User.query.filter_by(firebase_uid=firebase_uid).first()
        if existing_user:
            return jsonify({'error': 'User with this Firebase UID already exists'}), 409

        # Create new user
        new_user = User(
            firebase_uid=firebase_uid,
            full_name=full_name,
            role=role
        )

        # Add to database
        db.session.add(new_user)
        db.session.commit()

        return jsonify({'message': 'User registered successfully'}), 201

    except Exception as e:
        db.session.rollback()
        return jsonify({'error': 'An error occurred during registration', 'details': str(e)}), 500
