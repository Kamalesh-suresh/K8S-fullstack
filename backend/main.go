package main

import (
	"log"
	"os"

	"backend/db"
	"backend/handlers"
	"backend/models"

	"github.com/gin-contrib/cors"
	"github.com/gin-gonic/gin"
	"github.com/joho/godotenv"
)

func main() {
	godotenv.Load()

	db.Connect()
	db.DB.AutoMigrate(&models.Product{})

	r := gin.Default()
	r.Use(cors.Default())

	api := r.Group("/api")
	api.GET("/products", handlers.GetProducts)
	api.GET("/products/:id", handlers.GetProduct)
	api.POST("/products", handlers.CreateProduct)
	api.PUT("/products/:id", handlers.UpdateProduct)
	api.DELETE("/products/:id", handlers.DeleteProduct)

	port := os.Getenv("PORT")
	if port == "" {
		port = "8080"
	}

	log.Println("Server running on port", port)
	r.Run(":" + port)
}
