ARG APP_PROJECT
ARG APP_DLL

FROM mcr.microsoft.com/dotnet/sdk:10.0 AS build
ARG APP_PROJECT
WORKDIR /src
COPY . .
RUN dotnet restore "${APP_PROJECT}"
RUN dotnet publish "${APP_PROJECT}" --configuration Release --output /app/publish --no-restore

FROM mcr.microsoft.com/dotnet/aspnet:10.0 AS runtime
ARG APP_DLL
WORKDIR /app
COPY --from=build /app/publish .
ENV ASPNETCORE_HTTP_PORTS=8080
ENTRYPOINT ["sh", "-c", "dotnet \"$APP_DLL.dll\""]
