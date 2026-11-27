package com.example.lab2;

import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.MockMvc;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

@SpringBootTest
@AutoConfigureMockMvc
class AuthFlowTest {

    @Autowired MockMvc mvc;

    @Test
    void statusPageIsAvailable() throws Exception {
        mvc.perform(get("/")).andExpect(status().isOk())
                .andExpect(jsonPath("$.service").value("RBPO lab6"));
    }

    @Test
    void apiIsAvailableWithoutLogin() throws Exception {
        mvc.perform(post("/api/software-products").contentType(MediaType.APPLICATION_JSON)
                        .content("{\"name\":\"Lab6 product\"}"))
                .andExpect(status().isCreated());
        mvc.perform(get("/api/software-products")).andExpect(status().isOk());
    }
}
