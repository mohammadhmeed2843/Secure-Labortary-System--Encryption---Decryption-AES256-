## Run with Docker

### Prerequisites

- Docker Desktop
- Docker Compose

### Start the application

Set your database credentials in PowerShell:

```powershell
$env:DB_USER = "securelab"
$env:DB_PASSWORD = "your_secure_password"
```

Run the following command:

```powershell
docker compose -f "https://github.com/mohammadhmeed2843/Secure-Labortary-System--Encryption---Decryption-AES256-.git#main:compose.release.yaml" up -d
```

Access the application at:

http://localhost:6080

The application and PostgreSQL database images are automatically downloaded from Docker Hub. No manual cloning or building is required.
