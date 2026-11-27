package com.example.lab2.dto;

import jakarta.validation.constraints.NotBlank;

/**
 * Запрос регистрации. Поля роли здесь нет намеренно: самостоятельно получить
 * повышенную роль нельзя, лишние поля в JSON (например "roles") игнорируются.
 */
public class RegisterRequest {
    @NotBlank
    private String username;
    @NotBlank
    private String password;

    public String getUsername() { return username; }
    public void setUsername(String username) { this.username = username; }
    public String getPassword() { return password; }
    public void setPassword(String password) { this.password = password; }
}
