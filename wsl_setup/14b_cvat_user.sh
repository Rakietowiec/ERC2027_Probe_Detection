#!/usr/bin/env bash
# Create your CVAT admin account (asks for a username, email and password - pick your own).
docker exec -it cvat_server bash -ic 'python3 ~/manage.py createsuperuser'
echo; read -p "Done. Press Enter to close."
