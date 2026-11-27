package com.example.lab2.controller;

import jakarta.servlet.http.HttpServletRequest;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RestController;

import java.util.LinkedHashMap;
import java.util.Map;

/** Открытая главная страница: показывает, что соединение установлено по TLS. */
@RestController
public class StatusController {

    @GetMapping("/")
    public Map<String, Object> status(HttpServletRequest request) {
        Map<String, Object> body = new LinkedHashMap<>();
        body.put("service", "RBPO lab6");
        body.put("https", request.isSecure());
        body.put("tlsProtocol", request.getAttribute("org.apache.tomcat.util.net.secure_protocol_version"));
        body.put("cipherSuite", request.getAttribute("jakarta.servlet.request.cipher_suite"));
        body.put("api", "/api/software-products, /api/users, /api/development-tasks, ...");
        return body;
    }
}
