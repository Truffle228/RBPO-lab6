package com.example.lab2.controller;

import com.example.lab2.dto.RegisterRequest;
import com.example.lab2.dto.UserResponse;
import com.example.lab2.service.UserService;
import jakarta.validation.Valid;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;

/** Регистрация. Дальнейшие запросы аутентифицируются через HTTP Basic (поверх TLS). */
@RestController
@RequestMapping("/auth")
public class AuthController {

    private final UserService userService;

    public AuthController(UserService userService) {
        this.userService = userService;
    }

    @PostMapping("/register")
    public ResponseEntity<UserResponse> register(@Valid @RequestBody RegisterRequest request) {
        return ResponseEntity.status(HttpStatus.CREATED)
                .body(new UserResponse(userService.register(request.getUsername(), request.getPassword())));
    }
}
