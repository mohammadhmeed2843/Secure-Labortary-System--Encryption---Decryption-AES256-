FROM eclipse-temurin:24-jdk
WORKDIR /app
COPY src/ ./src/
COPY lib/*.jar ./lib/
COPY lib/javafx-linux/ ./javafx/



FROM eclipse-temurin:24-jdk

WORKDIR /app

RUN apt-get update && apt-get install -y \
    libgtk-3-0 \
    libgl1 \
    libasound2t64 \
    fonts-dejavu \
    xvfb \
    x11vnc \
    novnc \
    websockify \
    xauth \
    x11-utils \
    && rm -rf /var/lib/apt/lists/*

COPY src/ ./src/
COPY lib/*.jar ./lib/
COPY lib/javafx-linux/ ./javafx/

RUN mkdir -p out \
    && find src -name "*.java" > sources.txt \
    && javac --module-path javafx/lib \
    --add-modules javafx.controls,javafx.fxml,javafx.swing \
    -cp "lib/*" -d out @sources.txt

COPY start.sh ./

RUN chmod +x start.sh

ENV DISPLAY=:99

EXPOSE 6080

CMD ["bash", "start.sh"]







